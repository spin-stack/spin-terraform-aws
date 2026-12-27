# The proxy on a machine of its own: the one address the internet is given, and nothing on it
# but Caddy. Whatever reaches it - a flaw in Caddy, a request it mishandles - lands on a machine
# that holds a CA certificate and its own TLS certificates, not on the one with the database and
# the encryption key.
#
# One proxy, replaced beside itself as the control plane is (instance.tf): the new machine
# restores the certificates the last one had from their bucket, starts Caddy, points
# proxy.<zone> at itself and takes the elastic IP, which is the moment the internet's
# connections move to it; then the group retires the old one.

# The proxy's own subnets, one per zone, where nothing else runs: the range the control plane
# takes a browser's address from (--trusted-proxy). A runner, in the public subnets, cannot
# claim to be a proxy by being in the VPC.
#trivy:ignore:AWS-0164
resource "aws_subnet" "edge" {
  count                   = length(local.zones)
  vpc_id                  = aws_vpc.this.id
  availability_zone       = local.zones[count.index]
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 136 + count.index)
  map_public_ip_on_launch = true
  tags                    = merge(local.tags, { Name = "${local.name}-edge-${local.zones[count.index]}" })
}

resource "aws_route_table_association" "edge" {
  count          = length(aws_subnet.edge)
  subnet_id      = aws_subnet.edge[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_iam_role" "proxy" {
  name                 = "${local.iam_name}-proxy"
  assume_role_policy   = data.aws_iam_policy_document.ec2_assume.json
  permissions_boundary = aws_iam_policy.boundary.arn
  tags                 = local.tags
}

resource "aws_iam_role_policy_attachment" "proxy_ssm" {
  role       = aws_iam_role.proxy.name
  policy_arn = aws_iam_policy.session_manager.arn
}

# Its document; its own certificates' bucket; the versions of the identity key and its CA; and, to
# take the installation over, its name, the elastic IP and its group's word. Nothing else of the
# volumes' bucket, and nothing the control plane has.
data "aws_iam_policy_document" "proxy" {
  statement {
    sid       = "ItsDocument"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = [local.document_arn["proxy"]]
  }
  # The last version written for its own release, after an update that was rolled back (iam.tf).
  statement {
    sid       = "ItsDocumentsVersions"
    actions   = ["s3:ListBucketVersions"]
    resources = [local.documents_bucket_arn]
    condition {
      test     = "StringEquals"
      variable = "s3:prefix"
      values   = [local.document_key["proxy"]]
    }
  }
  # Read and never written: it publishes the first version of each as id.<domain> (spin's
  # provider.IssuerSource), which no role may delete (boundary.tf) - of the keys a rotation makes,
  # only those its document lists (identity_keys) - so a control plane that writes another key
  # publishes nothing of it.
  statement {
    sid       = "TheIssuersVersions"
    actions   = ["s3:GetObjectVersion"]
    resources = [for k in local.issuer_keys : "${aws_s3_bucket.volumes.arn}/${k}"]
  }
  statement {
    sid       = "WhichVersionsTheyHave"
    actions   = ["s3:ListBucketVersions"]
    resources = [aws_s3_bucket.volumes.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = local.issuer_keys
    }
  }
  statement {
    sid       = "ItsCertificates"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.certificates.arn, "${aws_s3_bucket.certificates.arn}/*"]
  }
  statement {
    sid       = "ItsName"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [aws_route53_zone.internal.arn]
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "route53:ChangeResourceRecordSetsNormalizedRecordNames"
      values   = [local.proxy_host]
    }
  }
  # The one address, onto a proxy of this installation.
  statement {
    sid       = "TheAddress"
    actions   = ["ec2:AssociateAddress"]
    resources = ["${local.arn}:ec2:${local.region}:${local.account}:elastic-ip/${aws_eip.proxy.allocation_id}"]
  }
  statement {
    sid       = "OntoAProxy"
    actions   = ["ec2:AssociateAddress"]
    resources = ["${local.arn}:ec2:${local.region}:${local.account}:instance/*", "${local.arn}:ec2:${local.region}:${local.account}:network-interface/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/spin:role"
      values   = ["proxy"]
    }
    # This installation's proxy: another installation's in the account is a proxy too, and its
    # address is not this one's to take.
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/spin:installation"
      values   = [local.name]
    }
  }
  # Which machine had the address, to give it back to when this one fails its launch. Describe
  # has no resource to scope it to.
  statement {
    sid       = "ThePreviousProxy"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }
  statement {
    sid = "InService"
    actions = ["autoscaling:CompleteLifecycleAction", "autoscaling:RecordLifecycleActionHeartbeat",
    "autoscaling:RollbackInstanceRefresh"]
    resources = ["${local.arn}:autoscaling:${local.region}:${local.account}:autoScalingGroup:*:autoScalingGroupName/${local.proxy_group}"]
  }
}

resource "aws_iam_role_policy" "proxy" {
  name   = "spin"
  role   = aws_iam_role.proxy.id
  policy = data.aws_iam_policy_document.proxy.json
}

resource "aws_iam_instance_profile" "proxy" {
  name = "${local.iam_name}-proxy"
  role = aws_iam_role.proxy.name
  tags = local.tags
}

resource "aws_eip" "proxy" {
  domain = "vpc"
  tags   = merge(local.tags, { Name = "${local.name}-proxy", "spin:role" = "proxy" })
}

# Caddy's certificates and ACME account, kept for the next proxy: versioned, and no Object Lock -
# a certificate is replaced every sixty days and an old one is worth nothing. Reached, like the
# volumes' bucket, only through the VPC's endpoint.
# No access log: the proxy's role alone reaches it, unlike the volumes' (bucket.tf).
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "certificates" {
  bucket        = "${local.name}-proxy-${local.account}-${local.region}"
  force_destroy = true
  # Not "proxy": that value is what lets the control plane move the proxy's address (OntoAProxy).
  tags = merge(local.tags, { "spin:role" = "certificates" })
}

resource "aws_s3_bucket_versioning" "certificates" {
  bucket = aws_s3_bucket.certificates.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "certificates" {
  bucket = aws_s3_bucket.certificates.id
  rule {
    id     = "old-certificates"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

resource "aws_s3_bucket_public_access_block" "certificates" {
  bucket                  = aws_s3_bucket.certificates.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "certificates" {
  bucket = aws_s3_bucket.certificates.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# SSE-S3: only the proxy's role reaches the bucket, and a KMS key would keep out no second reader.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "certificates" {
  bucket = aws_s3_bucket.certificates.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "certificates" {
  statement {
    sid     = "ObjectsOnlyFromTheVPC"
    effect  = "Deny"
    actions = ["s3:GetObject*", "s3:PutObject*", "s3:DeleteObject*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = ["${aws_s3_bucket.certificates.arn}/*"]
    condition {
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = [aws_vpc_endpoint.s3.id]
    }
  }
  statement {
    sid     = "TLSOnly"
    effect  = "Deny"
    actions = ["s3:*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = [aws_s3_bucket.certificates.arn, "${aws_s3_bucket.certificates.arn}/*"]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# None while the installation is being removed, as the volumes' (bucket.tf): force_destroy alone
# empties a bucket whose policy refuses the destroy's deletes, the root account's included.
resource "aws_s3_bucket_policy" "certificates" {
  count      = var.decommission ? 0 : 1
  bucket     = aws_s3_bucket.certificates.id
  policy     = data.aws_iam_policy_document.certificates.json
  depends_on = [aws_s3_bucket_public_access_block.certificates]
}

resource "aws_launch_template" "proxy" {
  name_prefix            = "${local.name}-proxy-"
  image_id               = local.image["proxy"]
  instance_type          = var.proxy_instance_type
  vpc_security_group_ids = [aws_security_group.proxy.id]
  user_data              = base64encode(local.user_data["proxy"])

  iam_instance_profile {
    arn = aws_iam_instance_profile.proxy.arn
  }

  metadata_options {
    http_tokens = "required"
    # One hop: nothing but the machine itself asks for the instance's role.
    http_put_response_hop_limit = 1
    # Said rather than left to AWS's default: a second address of the metadata service is a second
    # one every rule that keeps it away has to name.
    http_protocol_ipv6     = "disabled"
    instance_metadata_tags = "disabled"
  }

  block_device_mappings {
    device_name = local.root_device["proxy"]
    ebs {
      volume_type           = "gp3"
      volume_size           = 20
      encrypted             = true
      kms_key_id            = aws_kms_key.disks.arn
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, local.release_tag, { Name = "${local.name}-proxy", "spin:role" = "proxy", "spin:starts-on" = local.proxy_starts_on })
  }
  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.tags, { Name = "${local.name}-proxy", "spin:role" = "proxy" })
  }
  tags = local.tags
}

resource "aws_autoscaling_group" "proxy" {
  name                = local.proxy_group
  min_size            = 1
  max_size            = 2
  desired_capacity    = 1
  vpc_zone_identifier = aws_subnet.edge[*].id
  health_check_type   = "EC2"
  # As the control plane's: the hook decides, and a wait that gave up would have the next
  # apply destroy this group (instance.tf).
  wait_for_capacity_timeout = "0"

  launch_template {
    id      = aws_launch_template.proxy.id
    version = aws_launch_template.proxy.latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 100
      max_healthy_percentage = 200
      instance_warmup        = 60
      # As the control plane's (instance.tf).
      auto_rollback = true
    }
  }

  initial_lifecycle_hook {
    name                 = "ready"
    lifecycle_transition = "autoscaling:EC2_INSTANCE_LAUNCHING"
    # The boot beats while it works, this one through a wait for a first control plane to answer
    # as well (instance.tf).
    heartbeat_timeout = local.heartbeat_timeout
    default_result    = "ABANDON"
  }

  # As the control plane's: a hook nothing reads back is not a reason to replace the group
  # (instance.tf).
  lifecycle {
    ignore_changes = [initial_lifecycle_hook]
  }

  dynamic "tag" {
    for_each = merge(local.tags, { Name = "${local.name}-proxy" })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  depends_on = [aws_route.internet, aws_s3_bucket_policy.certificates, aws_iam_role_policy.proxy, aws_s3_object.document]
}

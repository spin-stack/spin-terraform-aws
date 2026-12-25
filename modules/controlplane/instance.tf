# One machine that holds nothing the installation cannot lose. The database runs on it and is
# archived as it is written to a bucket of its own (database_bucket.tf), the key is agreed with KMS
# at every start (attested_key.tf) and the CA is in SSM (secrets.tf): a replaced instance reads its
# document, restores the database from the archive and serves it.

# Spin OS of this installation's release (spin-stack/ami), one image per role: the image is the
# release and the role - a machine of it runs that release's part for that role and no other, from
# a root it cannot write, under a Secure Boot key of that role's - so the release names the images.
# Where each is, role by role and region by region, is the image catalog, read through the spin
# provider: spin_version names a release or a channel, and the provider answers the release and
# its images only as the release's workflow signed them (spin-terraform-aws#130). image_ids names
# them outright - builds of your own - and then nothing is read from the catalog.
data "spin_release" "this" {
  count   = length(var.image_ids) > 0 ? 0 : 1
  version = var.spin_version
}

locals {
  roles           = ["control-plane", "runner", "proxy"]
  release         = length(var.image_ids) > 0 ? var.spin_version : data.spin_release.this[0].release
  released_images = length(var.image_ids) > 0 ? {} : { for role in local.roles : role => try(data.spin_release.this[0].images[role][local.region], "") }
  images_wanted   = length(var.image_ids) > 0 ? var.image_ids : local.released_images
}

# The catalog's image ids are not what its release signs - its PCRs are - so a released image is
# one the publishing account owns: an id the catalog names that is anybody else's is no image of
# the release. One of your own (image_ids) is the operator's to name, and has no owner asked of it.
data "aws_ami" "spin_os" {
  for_each           = toset(local.roles)
  include_deprecated = true
  owners             = length(var.image_ids) > 0 ? null : [var.image_publisher]
  filter {
    name   = "image-id"
    values = [local.images_wanted[each.key]]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "boot-mode"
    values = ["uefi"]
  }
  lifecycle {
    precondition {
      condition     = local.images_wanted[each.key] != ""
      error_message = "${local.release} has no Spin OS image for the ${each.key} in ${local.region}: the catalog has it in [${join(", ", keys(try(data.spin_release.this[0].images[each.key], {})))}]. Publish it there (spin-stack/ami), or name the images with image_ids."
    }
    # A runner's or a proxy's image no machine of could prove it booted is one no host of joins and
    # no proxy of is given its token (host_attestation in config.tf).
    precondition {
      condition     = !contains(["runner", "proxy"], each.key) || length(local.pcrs_of[each.key]) > 0
      error_message = length(var.image_ids) > 0 ? "image_ids names images of your own: image_measurements are their PCRs, and a host joins only as the runner's, the proxy is given its token only as the proxy's." : "${local.release} has no build of its ${each.key}'s image the catalog trusts: no machine of it could prove what it booted. Publish one (spin-stack/ami), or give its manifests' PCRs as image_measurements."
    }
    # A writer's image - the runner's, the control plane's - whose release signed nothing of it is
    # one whose machines' writes no verifier believes (spin F6b).
    precondition {
      condition     = !contains(["runner", "control-plane"], each.key) || alltrue([for b in local.signed_of[each.key] : b.statement != null && b.bundle != null])
      error_message = "the ${each.key}'s image has no statement of its PCRs its release signed, with its bundle: image_measurements without statement and bundle (spin-os images sign writes both)."
    }
  }
}

locals {
  # The release a machine is of, for the plans that find it running (attested_key.tf): none for images
  # of your own, which the catalog does not have.
  release_tag = length(var.image_ids) > 0 ? {} : { "spin:release" = local.release }
  image       = { for role, ami in data.aws_ami.spin_os : role => ami.id }
  # Each image's root device, where a machine's root volume is sized: Spin OS's is /dev/xvda.
  root_device = { for role, ami in data.aws_ami.spin_os : role => ami.root_device_name }

  # What each machine starts on, as the tag that makes a change to it a new launch template: a
  # machine reads its document at every start, and nothing else would roll the change out - its
  # user data names the object, which keeps its name whatever it holds. The hash is of what the
  # object is written with (config.tf), known at plan, where its ETag and version are not. The
  # control plane's includes the installation's configuration, which it applies when it starts.
  # Without the builds of a runner or a proxy on its way out (still_signed_of, still_trusted_of): they
  # leave the document once it is gone, which is no reason to replace the control plane again.
  controlplane_starts_on = sha256(join("\n", [yamlencode(merge(local.controlplane_document, {
    host_attestation = merge(local.controlplane_document.host_attestation, {
      runner = local.signed_of["runner"]
      proxy  = merge(local.controlplane_document.host_attestation.proxy, { builds = local.pcrs_of["proxy"] })
    })
  })), yamlencode(local.installation)]))
  proxy_starts_on = sha256(yamlencode(local.proxy_document))

  # The names the components dial each other by - the control plane's certificate carries
  # cp.<zone>, and every runner and proxy is configured with it - which each machine points at
  # itself (dns.tf). No address is fixed: an update stands a new machine beside the old.
  cp_host    = "cp.${var.internal_zone}"
  proxy_host = "proxy.${var.internal_zone}"
  url        = "https://${local.cp_host}:8080"

  # The groups of one each machine is in, by name, so a machine can speak for itself to its own.
  controlplane_group = "${local.name}-controlplane"
  proxy_group        = "${local.name}-proxy"

  # The launch template the runners module makes, which the control plane makes each host class's
  # group from; its name is the contract between the two modules.
  runner_template = "${local.name}-runner"
}

data "aws_ec2_instance_type" "controlplane" {
  instance_type = var.instance_type
}

data "aws_ec2_instance_type" "proxy" {
  instance_type = var.proxy_instance_type
}

resource "aws_launch_template" "controlplane" {
  name_prefix            = "${local.name}-controlplane-"
  image_id               = local.image["control-plane"]
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.controlplane.id]
  user_data              = base64encode(local.user_data["control-plane"])

  iam_instance_profile {
    arn = aws_iam_instance_profile.controlplane.arn
  }

  metadata_options {
    http_tokens = "required"
    # One hop: every process that asks for the role's credentials is on the machine itself.
    http_put_response_hop_limit = 1
    # Said rather than left to AWS's default, as the proxy's.
    http_protocol_ipv6     = "disabled"
    instance_metadata_tags = "disabled"
  }

  block_device_mappings {
    device_name = local.root_device["control-plane"]
    ebs {
      volume_type           = "gp3"
      volume_size           = var.root_volume_gb
      encrypted             = true
      kms_key_id            = aws_kms_key.disks.arn
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, local.release_tag, { Name = "${local.name}-controlplane", "spin:role" = "controlplane", "spin:starts-on" = local.controlplane_starts_on })
  }
  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.tags, { Name = "${local.name}-controlplane", "spin:role" = "controlplane" })
  }
  tags = local.tags
}

# One control plane, replaced beside itself. A change to what a machine is - the release, the
# image, the size - is a new launch template version, and the refresh starts a machine of it
# before retiring the old one (100% healthy, up to 200%). The new machine points cp.<zone> at
# itself and starts, which takes the term: the old one, superseded, closes and stays down, and
# every runner and the proxy reconnect to the name within seconds. The swap stops no workspace:
# each is its runner's. A new release does, ten minutes after it refuses the runner of the old one
# (spin's docs/releases.md). The launch hook holds the refresh until the new machine leads, and
# abandons it - leaving the old - if it never does (spin's internal/boot).
#
# A change to the document alone is not a new template version: the document is read at every
# start, and the refresh that brings it in is `aws autoscaling start-instance-refresh`.
resource "aws_autoscaling_group" "controlplane" {
  name                = local.controlplane_group
  min_size            = 1
  max_size            = 2
  desired_capacity    = 1
  vpc_zone_identifier = aws_subnet.public[*].id
  health_check_type   = "EC2"
  # Terraform does not wait for the machine: whether one is in service is the launch hook's
  # answer, which takes as long as a first boot takes and abandons the machine if it never
  # leads. A wait that gives up would mark this group as half-created, and the next apply
  # destroys and remakes a group whose only problem was a slow boot.
  wait_for_capacity_timeout = "0"

  launch_template {
    id      = aws_launch_template.controlplane.id
    version = aws_launch_template.controlplane.latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 100
      max_healthy_percentage = 200
      instance_warmup        = 60
      # A refresh whose machine never comes into service puts the group back on the template it
      # had: otherwise the old machine goes on serving while the group holds the one that failed,
      # and the next replacement - an unhealthy machine, a zone lost - boots that.
      auto_rollback = true
    }
  }

  initial_lifecycle_hook {
    name                 = "ready"
    lifecycle_transition = "autoscaling:EC2_INSTANCE_LAUNCHING"
    # The boot beats while it works, so this is how long it may be silent - not how long the
    # release, the database and the base image's first look take.
    heartbeat_timeout = local.heartbeat_timeout
    default_result    = "ABANDON"
  }

  # The hook is given at creation and never read back, so a group that has one reads as a group
  # with none - and the provider answers a hook it cannot see by replacing the group, which
  # takes the installation down to change nothing. The group's own hook is the authority.
  lifecycle {
    ignore_changes = [initial_lifecycle_hook]
  }

  dynamic "tag" {
    for_each = merge(local.tags, { Name = "${local.name}-controlplane" })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  depends_on = [
    # Gone before the groups it makes are taken away (the runners module's groups.tf), so none is
    # made again.
    var.runner_groups,
    # What the machine starts on, and what the document names.
    aws_s3_object.document,
    aws_ssm_parameter.installation,
    aws_kms_key.encryption,
    aws_ssm_parameter.ca,
    # The installer checks the bucket and a credential minted under the role; both exist and
    # the bucket answers only through the endpoint.
    aws_s3_bucket_policy.volumes,
    aws_s3_bucket_object_lock_configuration.volumes,
    # The database's archive, which the first boot starts and every later one restores from.
    aws_s3_bucket_policy.database,
    aws_s3_bucket_object_lock_configuration.database,
    # Or the database its owner runs, the CA its certificate is checked against, and the way to it
    # (database.tf): none of them while the database is its own.
    aws_rds_cluster_instance.database,
    aws_s3_object.database_ca,
    aws_vpc_security_group_egress_rule.controlplane_to_database,
    aws_vpc_security_group_egress_rule.controlplane_to_existing_database,
    # Where a root shell's recordings are kept, locked: no shell opens on a bucket without it.
    aws_s3_bucket_object_lock_configuration.logs,
    aws_iam_role_policy.controlplane,
    aws_iam_role_policy.runner_scope,
    aws_route.internet,
    aws_vpc_endpoint.s3,
  ]
}

# What this module promises about who reaches what, held against its plan. Nothing is applied
# and no account is asked: the provider plans with credentials it never checks, and what it
# would read from the account is given here.

provider "aws" {
  region                      = "us-east-2"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "123456789012" }
}

override_data {
  target = data.aws_ec2_instance_type.controlplane
  values = { default_vcpus = 2 }
}

# No machine of the installation runs yet, but where a run says so.
override_data {
  target = data.aws_instances.running
  values = { ids = [] }
}

# The Spin OS image of the release, as spin-stack/ami registers one.
override_data {
  target = data.aws_ami.spin_os
  values = { id = "ami-0123456789abcdef0", root_device_name = "/dev/xvda" }
}

override_data {
  target = data.aws_ec2_instance_type.proxy
  values = { default_vcpus = 2 }
}

override_data {
  target = data.aws_region.current
  values = { region = "us-east-2", name = "us-east-2" }
}

override_data {
  target = data.aws_availability_zones.available
  values = { names = ["us-east-2a", "us-east-2b", "us-east-2c"] }
}

# Route 53's checkers' published networks, which a proxy closed to everyone else lets in.
override_data {
  target = data.aws_ip_ranges.health_checks
  values = { cidr_blocks = ["15.177.0.0/18", "54.243.31.192/26"] }
}

# Known at plan, so what carries them can be asserted on: the roles' boundary, and the user
# data, which names the runner scope and the data volume.
override_resource {
  target = aws_iam_policy.boundary
  values = { arn = "arn:aws:iam::123456789012:policy/spin-us-east-2-boundary" }
}

override_resource {
  target = aws_iam_policy.session_manager
  values = { arn = "arn:aws:iam::123456789012:policy/spin-us-east-2-session-manager" }
}

override_resource {
  target = aws_iam_role.runner_scope
  values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-runner-scope" }
}

override_resource {
  target = aws_kms_key.identity
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/00000000-0000-0000-0000-000000000001" }
}

# The KMS key the control plane's key is agreed with, which its document names.
override_resource {
  target = aws_kms_key.encryption
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/00000000-0000-4000-8000-000000000002" }
}

# The volumes' KMS key and the role its keys are granted under, which the document names.
override_resource {
  target = aws_kms_key.volumes
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/volumes" }
}

# The machines' disks' key, which their launch templates name.
override_resource {
  target = aws_kms_key.disks
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/disks" }
}

override_resource {
  target = aws_iam_role.volume_keys
  values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-volume-keys" }
}

override_resource {
  target = aws_iam_role.identity_keys
  values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-identity-keys" }
}

# The buckets' ARNs, so what each role is given of which bucket can be read at plan.
override_resource {
  target = aws_s3_bucket.database
  values = { arn = "arn:aws:s3:::spin-database-123456789012-us-east-2" }
}

override_resource {
  target = aws_s3_bucket.database_handover
  values = { arn = "arn:aws:s3:::spin-database-handover-123456789012-us-east-2" }
}

override_resource {
  target = aws_s3_bucket.volumes
  values = { arn = "arn:aws:s3:::spin-volumes-123456789012-us-east-2" }
}

# The boot log group's, so each role's policy names its streams at plan.
override_resource {
  target = aws_cloudwatch_log_group.boot
  values = { arn = "arn:aws:logs:us-east-2:123456789012:log-group:/spin/spin/boot" }
}

override_resource {
  target = aws_s3_bucket.logs
  values = { arn = "arn:aws:s3:::spin-logs-123456789012-us-east-2" }
}

# What the machines' user data names, known here so it can be read at plan.
override_resource {
  target = aws_route53_zone.internal
  values = { zone_id = "Z0SPININTERNAL", arn = "arn:aws:route53:::hostedzone/Z0SPININTERNAL" }
}

override_resource {
  target = aws_s3_bucket.certificates
  values = { arn = "arn:aws:s3:::spin-proxy-123456789012-us-east-2" }
}

override_resource {
  target = aws_vpc.this
  values = { id = "vpc-0spin" }
}

override_resource {
  target = aws_eip.proxy
  values = { allocation_id = "eipalloc-0123456789abcdef0", public_ip = "203.0.113.10" }
}

# The runners' subnets, which the installation's fleet names, and so what its document is hashed
# over: known once the network is, as they are on every apply but the first.
override_resource {
  target = aws_subnet.public
  values = { id = "subnet-0spin" }
}


# The CA's certificate, which the proxy's and the runners' documents carry.
override_resource {
  target = tls_self_signed_cert.ca
  values = { cert_pem = "-----BEGIN CERTIFICATE-----\nthe installation's CA\n-----END CERTIFICATE-----\n" }
}

variables {
  spin_version = "v20260921.02"
  domain       = "example.com"
  # Images of your own, with the control plane's PCRs: nothing is read from the catalog. The runs of
  # the machines' images ask the catalog, through override_data.
  image_ids = {
    "control-plane" = "ami-0123456789abcdef0"
    runner          = "ami-0aaaaaaaaaaaaaaaa"
    proxy           = "ami-0bbbbbbbbbbbbbbbb"
  }
  image_measurements = {
    "control-plane" = [{
      pcr4      = "444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
      pcr7      = "777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
      pcr12     = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      statement = "Y29udHJvbC1wbGFuZSBzdGF0ZW1lbnQ="
      bundle    = "eyJzaWduZWQiOiJjb250cm9sLXBsYW5lIn0="
    }]
    runner = [{
      pcr4      = "aaaa44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
      pcr7      = "aaaa77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
      pcr12     = "aaaacccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      statement = "cnVubmVyIHN0YXRlbWVudA=="
      bundle    = "eyJzaWduZWQiOiJydW5uZXIifQ=="
    }]
    proxy = [{
      pcr4  = "bbbb44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
      pcr7  = "bbbb77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
      pcr12 = "bbbbcccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
    }]
  }
}

# A subnet in every zone the region has, up to availability_zones: a zone left out is spot pools a
# runner is never drawn from. The region here has three.
run "every_zone_has_a_subnet" {
  command = plan

  assert {
    condition     = toset(aws_subnet.public[*].availability_zone) == toset(["us-east-2a", "us-east-2b", "us-east-2c"])
    error_message = "a zone of the region has no subnet for the machines"
  }
}

run "no_more_zones_than_asked" {
  command = plan
  variables {
    availability_zones = 2
  }
  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.edge) == 2
    error_message = "subnets in more zones than availability_zones"
  }
}

run "the_internet_reaches_the_proxy_alone" {
  command = plan

  # The control plane's one ingress rule is from another group, never from an address range.
  assert {
    condition     = aws_vpc_security_group_ingress_rule.controlplane_from_proxy.cidr_ipv4 == null && aws_vpc_security_group_ingress_rule.controlplane_from_proxy.from_port == 8080
    error_message = "the control plane takes something from an address range, or on a port other than 8080"
  }
  assert {
    condition     = aws_vpc_security_group_egress_rule.controlplane.from_port == 443 && aws_vpc_security_group_egress_rule.controlplane.to_port == 443 && aws_vpc_security_group_egress_rule.controlplane.ip_protocol == "tcp"
    error_message = "the control plane reaches the internet on something other than 443"
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.proxy_http.from_port == 80 && aws_vpc_security_group_ingress_rule.proxy_http.to_port == 80
    error_message = "the proxy's open rule is not the ACME challenge's port alone"
  }
  assert {
    condition     = alltrue([for r in aws_vpc_security_group_ingress_rule.proxy_https : r.from_port == 443 && r.to_port == 443])
    error_message = "the users' rule on the proxy opens more than 443"
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.proxy_https_vpc.cidr_ipv4 == var.vpc_cidr
    error_message = "the runners' relay rule is wider than the VPC"
  }
  assert {
    condition     = aws_vpc_security_group_egress_rule.proxy_web.from_port == 443 && aws_vpc_security_group_egress_rule.proxy_web.to_port == 443 && aws_vpc_security_group_egress_rule.proxy_to_controlplane.from_port == 8080
    error_message = "the proxy reaches out on something other than the control plane's 8080 and the web"
  }
}

run "a_list_of_networks_closes_the_proxy_to_everyone_else" {
  command = plan
  variables {
    proxy_allowed_cidrs = ["203.0.113.0/24", "198.51.100.0/24"]
  }
  assert {
    condition     = toset([for r in aws_vpc_security_group_ingress_rule.proxy_https : r.cidr_ipv4]) == toset(["203.0.113.0/24", "198.51.100.0/24"])
    error_message = "the proxy's 443 is open to more than the networks listed"
  }
}

run "the_machines" {
  command = plan

  assert {
    condition = alltrue([for t in [aws_launch_template.controlplane, aws_launch_template.proxy] :
      t.metadata_options[0].http_tokens == "required" && t.metadata_options[0].http_put_response_hop_limit == 1 &&
    t.metadata_options[0].http_protocol_ipv6 == "disabled" && t.metadata_options[0].instance_metadata_tags == "disabled"])
    error_message = "a machine answers IMDSv1 or over IPv6, says its tags there, or its role is reachable from further than the machine itself"
  }
  assert {
    condition = alltrue([for t in [aws_launch_template.controlplane, aws_launch_template.proxy] :
    t.block_device_mappings[0].ebs[0].encrypted == "true" && t.block_device_mappings[0].ebs[0].kms_key_id == "arn:aws:kms:us-east-2:123456789012:key/disks"])
    error_message = "a disk is not encrypted under the installation's key"
  }
  assert {
    condition     = output.disk_key_arn == "arn:aws:kms:us-east-2:123456789012:key/disks"
    error_message = "the runners module is not given the key the machines' disks are under"
  }
  # Only Auto Scaling, which starts every one of the machines, uses the disks' key; the account
  # keeps it and nothing else may use it.
  assert {
    condition = alltrue([for s in jsondecode(data.aws_iam_policy_document.disks.json).Statement :
      s.Sid == "TheAccountKeepsTheKey" ? !anytrue([for a in s.Action : contains(["kms:Decrypt", "kms:Encrypt", "kms:CreateGrant"], a) || startswith(a, "kms:GenerateDataKey") || startswith(a, "kms:ReEncrypt")]) :
      s.Condition.ArnEquals["aws:PrincipalArn"] == "arn:aws:iam::123456789012:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
    ])
    error_message = "the disks' key is used by a principal other than Auto Scaling's service-linked role"
  }
  # The database and the stores are on the control plane's own disk, which is the operator's to
  # size; the proxy holds Caddy and nothing else.
  assert {
    condition     = aws_launch_template.controlplane.block_device_mappings[0].ebs[0].volume_size == var.root_volume_gb && aws_launch_template.proxy.block_device_mappings[0].ebs[0].volume_size == 20
    error_message = "the control plane's disk is not the size asked for"
  }
  # The proxy in subnets of its own, which are what the control plane trusts a browser's
  # address from: a runner or the control plane itself is never among them. Declared in the
  # installation's configuration rather than installed on the machine, so the day this edge
  # changes is an apply.
  assert {
    condition     = length(setintersection(toset(aws_subnet.edge[*].cidr_block), toset(aws_subnet.public[*].cidr_block))) == 0
    error_message = "the proxy's subnets are not its own"
  }
  assert {
    condition     = toset(local.installation.settings.trusted_proxies) == toset(aws_subnet.edge[*].cidr_block)
    error_message = "the control plane takes a browser's address from somewhere a proxy is not alone"
  }
  assert {
    condition     = !strcontains(local.user_data["control-plane"], "--trusted-proxy") && !strcontains(yamlencode(local.controlplane_document), "trusted")
    error_message = "a machine is installed with who may name a browser, which is the installation's to say"
  }
}

# What a machine's user data is: its role and where the role's document is, as the two systemd
# credentials Spin OS's spin-boot takes - data, which nothing on the machine runs - and nothing
# else. Every step a boot takes is spin-boot's, in Go with tests, in an image whose root nothing
# can write.
run "a_machines_user_data_is_its_role_and_its_document" {
  command = plan

  assert {
    condition = alltrue([for role, u in local.user_data : jsondecode(u) == { "systemd.credentials" = [
      { name = "spin.role", text = role },
      { name = "spin.config", text = "s3://spin-docs-123456789012-us-east-2/${role}.yaml?region=us-east-2" },
    ] }])
    error_message = "a machine's user data is more than its role and its document, as systemd credentials"
  }
  assert {
    condition     = aws_launch_template.controlplane.image_id == "ami-0123456789abcdef0" && aws_launch_template.controlplane.block_device_mappings[0].device_name == "/dev/xvda"
    error_message = "the control plane does not boot the release's image, on its root device"
  }
  assert {
    condition = (
      base64decode(aws_launch_template.controlplane.user_data) == local.user_data["control-plane"] &&
      base64decode(aws_launch_template.proxy.user_data) == local.user_data["proxy"] &&
      output.runner_user_data == local.user_data["runner"]
    )
    error_message = "a machine is launched with other user data than its role's"
  }
}

# One of each, replaced beside itself: an update starts the new machine before it retires the
# old, and holds the old until the new one says it serves.
run "an_update_stands_the_new_machine_beside_the_old" {
  command = plan

  assert {
    condition = alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] :
      g.desired_capacity == 1 && g.max_size == 2 && g.instance_refresh[0].preferences[0].min_healthy_percentage == 100 &&
    g.instance_refresh[0].preferences[0].max_healthy_percentage == 200])
    error_message = "an update retires a machine before its replacement is up"
  }
  assert {
    condition = alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] :
    anytrue([for h in g.initial_lifecycle_hook : h.lifecycle_transition == "autoscaling:EC2_INSTANCE_LAUNCHING" && h.default_result == "ABANDON"])])
    error_message = "a machine that never comes up replaces the one that works"
  }
  # Terraform waiting for a machine is Terraform giving up on a slow boot, marking the group as
  # half-created, and destroying it on the next apply - a group whose only problem was that a
  # first boot takes longer than the wait. The hook is what decides, and it abandons.
  assert {
    condition = alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] :
    g.wait_for_capacity_timeout == "0"])
    error_message = "an apply waits for a machine, so a slow boot has the next one destroy the group"
  }
  # A hook the provider gives at creation and never reads back reads as absent, and it answers
  # that by replacing the group: taking the installation down to change nothing.
  # lifecycle is not an attribute a plan can be asked about, so the files are.
  assert {
    condition = alltrue([for f in ["instance.tf", "proxy.tf"] :
    strcontains(file("${path.module}/${f}"), "ignore_changes = [initial_lifecycle_hook]")])
    error_message = "a hook nothing reads back can have the group replaced under the installation"
  }
  # A machine that fails its launch has its group roll the update back there and then: without the
  # grant the group launches the release that failed again, for up to an hour. Each its own group.
  assert {
    condition = alltrue([for m in [
      { group = aws_autoscaling_group.controlplane.name, role = data.aws_iam_policy_document.controlplane.statement },
      { group = aws_autoscaling_group.proxy.name, role = data.aws_iam_policy_document.proxy.statement },
      ] : flatten([for s in m.role : tolist(s.resources) if s.effect != "Deny" && contains(s.actions, "autoscaling:RollbackInstanceRefresh")]) ==
      ["arn:aws:autoscaling:us-east-2:123456789012:autoScalingGroup:*:autoScalingGroupName/${m.group}"]
    ])
    error_message = "a machine that fails cannot roll its own group back, or can roll back another's"
  }
  # The hook's timeout is how long a machine may say nothing, not how long a boot may take: a
  # machine that dies - or that somebody terminated - is abandoned in minutes, and a first boot
  # that needs half an hour beats its way through it.
  assert {
    condition = alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] :
    anytrue([for h in g.initial_lifecycle_hook : h.heartbeat_timeout == 300])])
    error_message = "the hook waits out a long silence, so a machine that is gone holds the group"
  }
  # The boot beats more often than the hook's timeout, in the group and at the hook the group
  # holds the machine by; the order a machine takes the installation over in, and how it hands
  # it back, are spin-boot's and tested there (spin's internal/boot).
  assert {
    condition = alltrue([for d in [local.controlplane_document, local.proxy_document] : (
      d.install.launch.aws.heartbeat == "60s" && d.install.launch.aws.hook == "ready" &&
      contains([local.controlplane_group, local.proxy_group], d.install.launch.aws.group)
    )]) && alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] : anytrue([for h in g.initial_lifecycle_hook : h.name == "ready"])])
    error_message = "a boot says nothing while it works, or to a hook its group does not have, so its own silence is what abandons it"
  }
  # A change to what a machine starts on is a new template, which the refresh rolls out; one
  # whose machine never comes into service puts the group back on the template it had.
  assert {
    condition = (
      aws_launch_template.controlplane.tag_specifications[0].tags["spin:starts-on"] == sha256(join("\n", [yamlencode(local.controlplane_document), yamlencode(local.installation)])) &&
      aws_launch_template.proxy.tag_specifications[0].tags["spin:starts-on"] == sha256(yamlencode(local.proxy_document)) &&
      alltrue([for g in [aws_autoscaling_group.controlplane, aws_autoscaling_group.proxy] : g.instance_refresh[0].preferences[0].auto_rollback])
    )
    error_message = "a change to a document reaches no machine until something replaces it, or a failed update is left as the group's template"
  }
  # Each machine takes its own name, in the installation's zone, and the proxy its address.
  assert {
    condition = (
      local.controlplane_document.install.launch.aws.name == "cp.spin.internal" &&
      local.proxy_document.install.launch.aws.name == "proxy.spin.internal" &&
      local.controlplane_document.install.launch.aws.zone == "Z0SPININTERNAL" &&
      local.proxy_document.install.launch.aws.elastic_ip == "eipalloc-0123456789abcdef0" &&
      !contains(keys(local.controlplane_document.install.launch.aws), "elastic_ip")
    )
    error_message = "a machine takes a name or an address that is not its role's"
  }
  # The domain is given to this module and then to the installation: an installation that has
  # none takes every browser origin but localhost for another site, so the dashboard loads and a
  # workspace's terminal is refused — with the operator asked, in the setup pages, for the one
  # thing they had already said here.
  assert {
    condition     = local.installation.base_domain == "example.com" && local.proxy_document.domain == "example.com"
    error_message = "the installation is never told the domain it answers on"
  }
}

# The installation's secrets are this apply's to write and nobody else's. The encryption key no
# apply writes at all: it is agreed with KMS by an attested machine, and stored nowhere. Nor the
# first administrator's password: the control plane makes it, and its database is the one copy.
run "the_secrets_are_written_once_and_never_by_a_machine" {
  command = plan

  assert {
    condition = (
      !strcontains(file("${path.module}/secrets.tf"), "encryption_key") &&
      !strcontains(file("${path.module}/secrets.tf"), "random_password")
    )
    error_message = "the encryption key or the first administrator's password is written by an apply"
  }
  # A plan that would make the key's KMS key or the CA again is refused: a new key is a database
  # nothing opens, a new CA every runner distrusting the control plane. lifecycle is not an
  # attribute a plan can be asked about, so the files are.
  assert {
    condition = (
      length(regexall("prevent_destroy = true", file("${path.module}/secrets.tf"))) == 2 &&
      length(regexall("prevent_destroy = true", file("${path.module}/attested_key.tf"))) == 1
    )
    error_message = "the encryption key's KMS key or the CA can be replaced by an apply"
  }
  # The CA the control plane issues under, and the certificate everything else trusts it by: a CA
  # that can sign, and nothing but the certificate in a document another role reads.
  assert {
    condition = (
      tls_private_key.ca.algorithm == "ECDSA" && tls_private_key.ca.ecdsa_curve == "P384" &&
      tls_self_signed_cert.ca.is_ca_certificate && contains(tls_self_signed_cert.ca.allowed_uses, "cert_signing") &&
      tls_self_signed_cert.ca.early_renewal_hours == 0 &&
      aws_ssm_parameter.ca.type == "SecureString" &&
      local.controlplane_document.tls.ca_at == "ssm:///spin/spin/controlplane-ca?region=us-east-2" &&
      !strcontains(yamlencode(local.proxy_document), "PRIVATE KEY") && !strcontains(yamlencode(local.runner_document), "PRIVATE KEY")
    )
    error_message = "the CA is not ECDSA P-384, cannot sign, would be made again by an apply, or its key is in a document another role reads"
  }
  # Named in the control plane's document and read by it; nothing reads them on a machine's behalf.
  # The key is named by its KMS key, never given.
  assert {
    condition = (
      local.controlplane_document.encryption_key_attested.key == aws_kms_key.encryption.arn &&
      jsonencode(local.controlplane_document.encryption_key_attested.versions) == "[1]" &&
      jsonencode(local.controlplane_document.bootstrap_admin) == jsonencode({ email = "admin@example.com" }) &&
      !contains(keys(local.controlplane_document), "encryption_key") &&
      !contains(keys(local.controlplane_document), "encryption_key_at")
    )
    error_message = "the document holds a secret rather than where it is"
  }
  # No role of the installation writes a parameter, whatever policy it is given later.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "ssm:PutParameter") && contains(s.actions, "ssm:DeleteParameter*") &&
    s.resources == toset(["*"]) && length(s.condition) == 0])
    error_message = "a machine of the installation can write a parameter another machine starts on"
  }
  # Nor a document: of their bucket, a role may only read.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && length(setintersection(s.actions, ["s3:PutObject*", "s3:DeleteObject*", "s3:PutBucket*"])) == 3 &&
      length(s.condition) == 0 && s.resources == toset([
        "arn:aws:s3:::spin-docs-123456789012-us-east-2", "arn:aws:s3:::spin-docs-123456789012-us-east-2/*",
    ])])
    error_message = "a machine of the installation can write a document another machine starts on"
  }
  # Each role reads its own document, at any version of it, and which versions that one has. Nothing
  # tells it another role's, nor what else is in the bucket: a statement on more than this bucket is
  # one on it too.
  assert {
    condition = alltrue([for role, statements in {
      "control-plane" = data.aws_iam_policy_document.controlplane.statement
      proxy           = data.aws_iam_policy_document.proxy.statement
      } : {
      for s in statements : s.sid => {
        allows    = s.effect != "Deny", actions = s.actions, resources = s.resources
        condition = [for c in s.condition : "${c.test} ${c.variable} ${join(",", c.values)}"]
        } if anytrue([for a in s.actions : a == "*" || startswith(a, "s3:")]) && anytrue([for r in s.resources :
          startswith(r, "arn:aws:s3:::spin-docs-123456789012-us-east-2") ||
      startswith("arn:aws:s3:::spin-docs-123456789012-us-east-2", split("*", r)[0])])
      } == {
      ItsDocument = {
        allows    = true
        actions   = toset(["s3:GetObject", "s3:GetObjectVersion"])
        resources = toset(["arn:aws:s3:::spin-docs-123456789012-us-east-2/${role}.yaml"])
        condition = []
      }
      ItsDocumentsVersions = {
        allows    = true
        actions   = toset(["s3:ListBucketVersions"])
        resources = toset(["arn:aws:s3:::spin-docs-123456789012-us-east-2"])
        condition = ["StringEquals s3:prefix ${role}.yaml"]
      }
    }])
    error_message = "a role cannot read the versions of its document, or reads more of the documents' bucket than its own"
  }
  assert {
    condition = !anytrue([for d in [data.aws_iam_policy_document.controlplane, data.aws_iam_policy_document.proxy] :
    anytrue([for s in d.statement : s.effect != "Deny" && anytrue([for a in s.actions : startswith(a, "ssm:") && a != "ssm:GetParameter"])])])
    error_message = "a machine's role is granted more of SSM than reading its parameters"
  }
}

# What a machine starts on is one document in the documents' bucket, and the machine is told where
# it is and nothing else: no value in the document is also a flag on the machine, which is a fact
# in two places where the one that loses loses silently.
# The operator's file is what the installation declares, with what this module knows laid over it:
# its policies as it wrote them, its settings beside the module's own.
run "the_operators_file_is_the_installations" {
  command = plan
  variables {
    installation_config = <<-EOT
      settings:
        default_network_policies: [web]
      network_policies:
        - name: web
          allowPorts: [80, 443]
    EOT
  }

  assert {
    condition = (
      local.installation.network_policies[0].name == "web" &&
      local.installation.network_policies[0].allowPorts == [80, 443] &&
      local.installation.settings.default_network_policies == ["web"] &&
      local.installation.settings.telemetry_collector == "cp.spin.internal:4317" &&
      local.installation.base_domain == "example.com"
    )
    error_message = "the operator's file is not what the installation declares, beside what the module knows"
  }
}

# A rotation of the control plane's key is the next version in the list: the document names both,
# from the one KMS key - and the document is in the hash that makes a new launch template
# (instance.tf), so the machine is replaced onto it.
run "a_rotation_names_the_next_version_of_the_one_key" {
  command = plan
  variables {
    encryption_key_versions = [1, 2]
  }

  assert {
    condition = (
      jsonencode(local.controlplane_document.encryption_key_attested.versions) == "[1,2]" &&
      local.controlplane_document.encryption_key_attested.key == aws_kms_key.encryption.arn
    )
    error_message = "the document does not name both versions of the one key"
  }
}

# An identity key rotation is the list both documents carry: the control plane signs with and
# verifies against the keys the proxy publishes, so the two read one list, a retired key with when.
run "both_documents_list_the_same_identity_keys" {
  command = plan
  variables {
    identity_keys = [{ kid = "old", retired = "2026-11-20T00:00:00Z" }, { kid = "new" }]
  }

  assert {
    condition = (
      jsonencode(local.controlplane_document.identity.keys) == jsonencode([{ kid = "old", retired = "2026-11-20T00:00:00Z" }, { kid = "new" }]) &&
      jsonencode(local.proxy_document.identity_keys) == jsonencode(local.controlplane_document.identity.keys)
    )
    error_message = "the control plane's and the proxy's documents list other identity keys"
  }
}

run "an_identity_key_listed_twice_is_refused" {
  command = plan
  variables {
    identity_keys = [{ kid = "k" }, { kid = "k" }]
  }
  expect_failures = [var.identity_keys]
}

run "a_retired_time_that_is_no_time_is_refused" {
  command = plan
  variables {
    identity_keys = [{ kid = "k", retired = "next week" }]
  }
  expect_failures = [var.identity_keys]
}

# A list that cannot name keys is refused at plan: none, a version under 1, one twice.
run "no_versions_is_refused" {
  command = plan
  variables {
    encryption_key_versions = []
  }
  expect_failures = [var.encryption_key_versions]
}

run "a_version_twice_is_refused" {
  command = plan
  variables {
    encryption_key_versions = [1, 1]
  }
  expect_failures = [var.encryption_key_versions]
}

run "version_zero_is_refused" {
  command = plan
  variables {
    encryption_key_versions = [0, 1]
  }
  expect_failures = [var.encryption_key_versions]
}

# The runners' groups are the control plane's to make (spin's hostclass), from what this seeds: the
# template by name, never an image; where and how its machines start; the default kind of runner
# from the runner_* variables, beside the operator's own kinds, as the operator wrote them; and the
# most runners together.
run "the_installation_is_told_how_to_make_its_runners_groups" {
  command = plan
  variables {
    runner_vcpus          = { min = 16, max = 32 }
    runner_spot           = false
    runner_rollout        = "rolling"
    runner_data_volume_gb = 200
    max_runners           = 4
    installation_config   = <<-EOT
      host_classes:
        - {name: default, vcpus: {min: 2, max: 4}}
        - name: gpu
          instance_types: ["g6.*"]
          vcpus: {min: 8, max: 16}
          buffer: {workspaces: 1, size: {cpu: 4, memory_mb: 16384}}
    EOT
  }

  assert {
    condition = merge(jsondecode(local.installation.settings.autoscaling_fleet), { subnets = [] }) == {
      region        = "us-east-2", name = "spin", launch_template = "spin-runner", subnets = [],
      drain_seconds = 150, local_storage = "included", bare_metal = "excluded", rolling = true,
      tags          = { "spin:installation" = "spin" }
    } && length(jsondecode(local.installation.settings.autoscaling_fleet).subnets) == length(aws_subnet.public)
    error_message = "the installation is told something other than its template, subnets and how its machines start"
  }
  assert {
    condition     = !strcontains(local.installation.settings.autoscaling_fleet, "ami-")
    error_message = "the control plane is told an image: what a runner boots is the template's alone"
  }
  assert {
    condition     = local.installation.settings.autoscaling_max_hosts == 4
    error_message = "the installation is not told how many runners it may have"
  }
  # The default is the module's, whatever the file says of it; the file's others are its own.
  assert {
    condition = (
      length(local.installation.host_classes) == 2 &&
      local.installation.host_classes[0].name == "default" && local.installation.host_classes[0].vcpus.min == 16 &&
      local.installation.host_classes[0].spot == false &&
      local.installation.host_classes[1].name == "gpu"
    )
    error_message = "the default kind of runner is not this module's, or the operator's kinds are lost"
  }
  assert {
    condition     = local.installation.host_classes[1].buffer == { workspaces = 1, size = { cpu = 4, memory_mb = 16384 } }
    error_message = "an operator's kind reaches the installation without the room it keeps free"
  }
}

# The runners' role is passed - which making a group of their template asks - by the control plane
# alone, and no other role by anyone: passing one is starting a machine as something else.
run "only_the_control_plane_passes_only_the_runners_role" {
  command = plan

  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "iam:PassRole") && s.not_resources == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-runner"])
    ])
    error_message = "a role other than the runners' may be passed"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "iam:PassRole") && anytrue([for c in s.condition :
        c.test == "ArnNotEquals" && c.variable == "aws:PrincipalArn" && contains(c.values, "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane")
      ])
    ])
    error_message = "a role other than the control plane's may pass the runners' role"
  }
}

run "the_installation_is_in_its_document_and_not_on_its_machines" {
  command = plan

  assert {
    condition = (
      local.controlplane_document.database == {
        archive  = { bucket = "spin-database-123456789012-us-east-2", region = "us-east-2" }
        handover = { bucket = "spin-database-handover-123456789012-us-east-2", region = "us-east-2" }
      } &&
      local.controlplane_document.production &&
      local.controlplane_document.tls.extra_sans == ["cp.spin.internal"]
    )
    error_message = "the document does not say what the control plane needs before it can read its database"
  }
  assert {
    condition = (
      aws_s3_object.document["control-plane"].content == yamlencode(local.controlplane_document) &&
      aws_s3_object.document["proxy"].content == yamlencode(local.proxy_document) &&
      aws_s3_object.document["runner"].content == yamlencode(local.runner_document) &&
      alltrue([for role, o in aws_s3_object.document : o.key == "${role}.yaml" && o.content_type == "application/yaml"])
    )
    error_message = "a document is not what its object holds"
  }
  # The installation's own configuration is read by the control plane at every start, which seeds
  # the database from it: nothing applies it by hand on a machine.
  assert {
    condition = (
      local.controlplane_document.installation_at == "ssm:///spin/spin/installation?region=us-east-2" &&
      aws_ssm_parameter.installation.value == yamlencode(local.installation) &&
      aws_ssm_parameter.installation.type == "SecureString"
    )
    error_message = "the installation's configuration is not where its control plane reads it"
  }
  # What the release this machine installs and the store its volumes live in are: in the document,
  # so that the user data holds neither. Each says the release it was written for: by it a machine of
  # the release before finds its own among the versions its bucket keeps.
  assert {
    condition = (
      local.controlplane_document.install.release == "v20260921.02" &&
      local.proxy_document.install.release == "v20260921.02" &&
      local.runner_document.install.release == "v20260921.02" &&
      local.controlplane_document.install.store.bucket == "spin-volumes-123456789012-us-east-2" &&
      startswith(local.controlplane_document.install.store.principal, "arn:aws:iam::123456789012:role/")
    )
    error_message = "a document does not say what its machine installs, or which release it was written for"
  }
}

# A runner joins by who it is: its role, for this installation. The installation names the role
# and the policy its machines start under, and the runner's document the same audience; there is
# no token to mint, publish or read.
run "a_runner_joins_by_its_role" {
  command = plan

  assert {
    condition = (
      local.installation.host_join.audience == "spin:123456789012:us-east-2:spin" &&
      local.runner_document.install.join.audience == local.installation.host_join.audience &&
      local.installation.host_join.principals == [{ principal = "arn:aws:iam::123456789012:role/spin-us-east-2-runner", shutdown_grace = "100s", preemption_source = "aws" }]
    )
    error_message = "a runner joins for another installation than the one that names its role, or under no policy"
  }
  assert {
    condition = (
      local.controlplane_document.provider == "aws" &&
      local.proxy_document.provider == "aws" && local.runner_document.provider == "aws"
    )
    error_message = "a machine of this installation is not told it runs on AWS"
  }
  assert {
    condition     = !strcontains(yamlencode(local.runner_document), "token")
    error_message = "a runner is told where a token is"
  }
}

# The components dial each other by names only the VPC resolves, so a machine replaced is a
# record changed: the control plane's certificate carries its name, and the proxy and every
# runner are configured with it rather than an address.
run "the_components_reach_each_other_by_name" {
  command = plan

  assert {
    condition     = aws_route53_zone.internal.name == "spin.internal" && length(aws_route53_zone.internal.vpc) == 1
    error_message = "the installation's names are not a zone private to its VPC"
  }
  assert {
    condition     = aws_route53_zone.public.name == var.domain && length(aws_route53_zone.public.vpc) == 0
    error_message = "the domain's zone is not a public one of its own"
  }
  assert {
    condition     = toset(keys(aws_route53_record.app)) == toset(["app.${var.domain}", "tunnel.app.${var.domain}", "agents.${var.domain}", "id.${var.domain}", "*.ws.${var.domain}"])
    error_message = "the dashboard, the relay, the terminal, the agent's client, the issuer and the workspaces' names are not written into the domain's zone"
  }
  assert {
    condition     = local.controlplane_document.install.launch.aws.ttl == 10 && local.proxy_document.install.launch.aws.ttl == 10
    error_message = "a replaced machine's name is kept by clients longer than ten seconds"
  }
  assert {
    condition     = local.controlplane_document.tls.extra_sans == ["cp.spin.internal"] && output.url == "https://cp.spin.internal:8080"
    error_message = "the control plane's certificate does not carry the name it is reached by"
  }
  assert {
    condition = (
      local.proxy_document.control_plane == "https://cp.spin.internal:8080" &&
      local.runner_document.control_plane == "https://cp.spin.internal:8080" &&
      local.runner_document.relay_dial == "proxy.spin.internal:443" && output.relay_dial == "proxy.spin.internal:443"
    )
    error_message = "the control plane, or the runners' relay, is dialled by something other than its name"
  }
}

run "the_bucket" {
  command = plan

  assert {
    condition     = aws_s3_bucket.volumes.object_lock_enabled && aws_s3_bucket_versioning.volumes.versioning_configuration[0].status == "Enabled"
    error_message = "the bucket is not versioned under Object Lock"
  }
  assert {
    condition     = aws_s3_bucket_object_lock_configuration.volumes.rule[0].default_retention[0].mode == "GOVERNANCE"
    error_message = "the lock is not GOVERNANCE"
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.volumes.block_public_acls,
      aws_s3_bucket_public_access_block.volumes.block_public_policy,
      aws_s3_bucket_public_access_block.volumes.ignore_public_acls,
      aws_s3_bucket_public_access_block.volumes.restrict_public_buckets,
    ])
    error_message = "the bucket may be made public"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.bucket.statement :
    s.effect == "Deny" && contains(s.actions, "s3:GetObject*") && anytrue([for c in s.condition : c.variable == "aws:SourceVpce"])])
    error_message = "objects are not refused outside the VPC's endpoint"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.bucket.statement :
    s.effect == "Deny" && anytrue([for c in s.condition : c.variable == "aws:SecureTransport"])])
    error_message = "the bucket answers without TLS"
  }
}

# An installation keeps its data past a destroy unless it is being removed: no bucket that holds
# it is emptied by one, and every bucket refuses objects from outside the VPC.
run "a_destroy_keeps_the_data" {
  command = plan

  assert {
    condition = (
      !aws_s3_bucket.volumes.force_destroy && !aws_s3_bucket.database.force_destroy && !aws_s3_bucket.logs.force_destroy &&
      length(aws_s3_bucket_policy.volumes) == 1 && length(aws_s3_bucket_policy.database) == 1 &&
      length(aws_s3_bucket_policy.database_handover) == 1 &&
      length(aws_s3_bucket_policy.logs) == 1 && length(aws_s3_bucket_policy.certificates) == 1 &&
      length(aws_s3_bucket_policy.documents) == 1
    )
    error_message = "a destroy empties a bucket of data, or a bucket answers from outside the VPC"
  }
}

# Removed on purpose, applied first: the buckets lose the policies that refuse the destroy's
# deletes - it runs from outside the VPC, as the root account - and a destroy empties every one.
run "an_installation_being_removed_is_emptied_by_its_destroy" {
  command = plan
  variables {
    decommission = true
  }

  assert {
    condition = (
      aws_s3_bucket.volumes.force_destroy && aws_s3_bucket.database.force_destroy &&
      aws_s3_bucket.logs.force_destroy && aws_s3_bucket.certificates.force_destroy &&
      aws_s3_bucket.documents.force_destroy
    )
    error_message = "a bucket stops the destroy of an installation being removed"
  }
  assert {
    condition = (
      length(aws_s3_bucket_policy.volumes) == 0 && length(aws_s3_bucket_policy.database) == 0 &&
      length(aws_s3_bucket_policy.logs) == 0 && length(aws_s3_bucket_policy.certificates) == 0 &&
      length(aws_s3_bucket_policy.documents) == 0
    )
    error_message = "a bucket still refuses the destroy's deletes from outside the VPC"
  }
}

# An account may hold several installations: of different names in one region, and of one name in
# several regions. IAM is the account's, so what it names carries the region; the regional names
# are under the installation's; and the name is claimed in its region before anything is made
# under it - which holds only while every name is read through the claim, so no file but the
# claim's reads the variable.
run "an_account_holds_several_installations" {
  command = plan

  assert {
    condition = (
      aws_iam_role.controlplane.name == "spin-us-east-2-controlplane" &&
      aws_iam_instance_profile.controlplane.name == "spin-us-east-2-controlplane" &&
      aws_iam_role.proxy.name == "spin-us-east-2-proxy" &&
      aws_iam_instance_profile.proxy.name == "spin-us-east-2-proxy" &&
      aws_iam_role.runner_scope.name == "spin-us-east-2-runner-scope" &&
      aws_iam_role.flow[0].name == "spin-us-east-2-vpc-flow" &&
      aws_iam_policy.boundary.name == "spin-us-east-2-boundary" &&
      aws_iam_policy.session_manager.name == "spin-us-east-2-session-manager" &&
      alltrue([for r, p in aws_iam_policy.boot_log : p.name == "spin-us-east-2-${r}-boot-log"])
    )
    error_message = "an IAM name does not carry the region, so an installation of this name in another region of the account takes it"
  }
  assert {
    condition = alltrue([for n in [
      aws_ssm_parameter.claim.name, aws_ssm_parameter.ca.name,
      aws_ssm_parameter.installation.name,
      aws_cloudwatch_log_group.boot.name, aws_cloudwatch_log_group.flow[0].name,
    ] : startswith(n, "/spin/spin/")])
    error_message = "a parameter or a log group is not under the installation's /spin/<name>/"
  }
  assert {
    condition     = aws_ssm_parameter.claim.name == "/spin/spin/claim" && aws_ssm_parameter.claim.insecure_value == "spin"
    error_message = "the name is not claimed in its region"
  }
  assert {
    condition = alltrue([for f in fileset(path.module, "*.tf") :
    !strcontains(file("${path.module}/${f}"), "var.name") if !contains(["claim.tf", "variables.tf"], f)])
    error_message = "a name is read from the variable and not through the claim: it can be made before the claim refuses the installation"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.proxy.statement : s.sid == "OntoAProxy" &&
    anytrue([for c in s.condition : c.variable == "aws:ResourceTag/spin:installation" && toset(c.values) == toset(["spin"])])])
    error_message = "a proxy may take its address onto another installation's proxy"
  }
}

run "a_name_that_would_make_a_bucket_too_long_is_refused" {
  command = plan
  variables {
    name = "abcdefghijklmnopqrstuvwxyza"
  }
  expect_failures = [var.name]
}

run "a_name_a_bucket_could_not_have_is_refused" {
  command = plan
  variables {
    name = "spin--dev"
  }
  expect_failures = [var.name]
}

run "the_logs_bucket" {
  command = plan

  assert {
    condition     = aws_s3_bucket.logs.bucket != aws_s3_bucket.volumes.bucket
    error_message = "the logs are kept in the volumes' bucket"
  }
  assert {
    condition     = local.installation.settings.logs_bucket == aws_s3_bucket.logs.bucket
    error_message = "the control plane is not told where its logs go"
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.logs.block_public_acls,
      aws_s3_bucket_public_access_block.logs.block_public_policy,
      aws_s3_bucket_public_access_block.logs.ignore_public_acls,
      aws_s3_bucket_public_access_block.logs.restrict_public_buckets,
    ])
    error_message = "the logs bucket may be made public"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.logs_bucket.statement :
    s.effect == "Deny" && contains(s.actions, "s3:GetObject*") && anytrue([for c in s.condition : c.variable == "aws:SourceVpce"])])
    error_message = "the logs' objects are not refused outside the VPC's endpoint"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.logs_bucket.statement :
    s.effect == "Deny" && anytrue([for c in s.condition : c.variable == "aws:SecureTransport"])])
    error_message = "the logs bucket answers without TLS"
  }
  # A lifecycle deleting under the store would leave its metastore naming splits that are gone; the
  # volumes' access log is the one prefix that expires, and what else expires is only what a
  # rewrite or a delete left behind.
  assert {
    condition = alltrue([for r in aws_s3_bucket_lifecycle_configuration.logs.rule :
      length(r.expiration) == 0 || (length(r.filter) == 1 && r.filter[0].prefix == "s3-access/volumes/") ||
    (r.expiration[0].expired_object_delete_marker == true && coalesce(r.expiration[0].days, 0) == 0 && r.expiration[0].date == null)])
    error_message = "a lifecycle rule expires what the store's retention decides"
  }
  # A root shell's recordings are kept here, each locked until a date of its own: the bucket has
  # Object Lock on, and no default rule, which would lock every split the store writes.
  assert {
    condition     = aws_s3_bucket_versioning.logs.versioning_configuration[0].status == "Enabled"
    error_message = "the logs bucket is not versioned, and no recording in it can be locked"
  }
  assert {
    condition     = aws_s3_bucket_object_lock_configuration.logs.object_lock_enabled == "Enabled" && length(aws_s3_bucket_object_lock_configuration.logs.rule) == 0
    error_message = "the logs bucket's lock is off, or locks every split by a default rule"
  }
  assert {
    condition = anytrue([for r in aws_s3_bucket_lifecycle_configuration.logs.rule :
    length(r.noncurrent_version_expiration) == 1 && r.noncurrent_version_expiration[0].noncurrent_days == 1])
    error_message = "what the store rewrites or deletes is kept, and paid for, for ever"
  }
  assert {
    condition     = aws_s3_bucket_logging.volumes.target_bucket == aws_s3_bucket.logs.id && aws_s3_bucket_logging.volumes.target_prefix == "s3-access/volumes/"
    error_message = "the volumes' requests are not logged into the logs bucket"
  }
  # S3's delivery is the one writer from outside the VPC: for the volumes' log alone.
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.logs_bucket.statement :
      s.effect != "Allow" || (s.actions == toset(["s3:PutObject"]) &&
        s.resources == toset(["arn:aws:s3:::spin-logs-123456789012-us-east-2/s3-access/volumes/*"]) &&
    anytrue([for c in s.condition : c.variable == "aws:SourceArn" && c.values == tolist([aws_s3_bucket.volumes.arn])]))])
    error_message = "the logs bucket lets a writer in other than the volumes' access log"
  }
}

run "the_roles" {
  command = plan

  assert {
    condition = alltrue([for arn in [
      aws_iam_role.controlplane.permissions_boundary, aws_iam_role.runner_scope.permissions_boundary,
      aws_iam_role.proxy.permissions_boundary,
      aws_iam_role.flow[0].permissions_boundary, aws_iam_role.team_secrets.permissions_boundary,
    ] : arn == "arn:aws:iam::123456789012:policy/spin-us-east-2-boundary"])
    error_message = "a role carries no boundary"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "iam:Create*") && contains(s.actions, "iam:Attach*")])
    error_message = "the boundary lets a role write IAM"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "sts:AssumeRole") && s.not_resources == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-runner-scope", "arn:aws:iam::123456789012:role/spin-us-east-2-volume-keys", "arn:aws:iam::123456789012:role/spin-us-east-2-identity-keys", "arn:aws:iam::123456789012:role/spin-us-east-2-team-secrets"])])
    error_message = "the boundary lets a role become another than the runner scope, the volume keys, the identity key or the team secrets"
  }
  # Every role the control plane may assume is one the boundary lets it: a grant the boundary denies
  # is a feature that fails only on a real machine (the identity key, until this held).
  assert {
    condition = alltrue(flatten([for s in data.aws_iam_policy_document.controlplane.statement :
      [for r in s.resources : anytrue([for b in data.aws_iam_policy_document.boundary.statement :
      b.effect == "Deny" && contains(b.actions, "sts:AssumeRole") && contains(b.not_resources, r)])]
    if contains(s.actions, "sts:AssumeRole")]))
    error_message = "the control plane is granted a role its boundary denies it"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "ec2:*SecurityGroup*")])
    error_message = "the boundary lets a role open a security group"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
      s.effect == "Deny" && contains(s.actions, "s3:BypassGovernanceRetention") && contains(s.actions, "s3:PutBucket*") &&
    contains(s.actions, "s3:PutLifecycleConfiguration")])
    error_message = "the control plane can lift the bucket's lock, rewrite its policy or configure it"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.controlplane.statement :
      s.effect == "Deny" || length([for a in s.actions : a if a == "s3:*" ||
    (startswith(a, "s3:Put") && !contains(["s3:PutObject", "s3:PutObjectLegalHold", "s3:PutObjectRetention"], a))]) == 0])
    error_message = "the control plane is granted all of S3, or a bucket configuration to write"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "s3:PutLifecycleConfiguration")])
    error_message = "a role the boundary bounds can write a bucket's lifecycle"
  }
  assert {
    condition = anytrue([for r in aws_s3_bucket_lifecycle_configuration.volumes.rule :
    r.status == "Enabled" && anytrue([for n in r.noncurrent_version_expiration : n.noncurrent_days > var.object_lock_days])])
    error_message = "the volumes bucket keeps what a delete left forever, or asks to expire it while the lock still holds it"
  }
  assert {
    condition     = aws_iam_role.runner_scope.max_session_duration == 3600
    error_message = "a runner's credential can outlive its hour"
  }
  # What a machine moves to itself is its own name and the proxy's one address, and no more: the
  # role grants that alone, and the boundary refuses any other zone or address whatever is
  # granted.
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.proxy.statement :
      !contains(s.actions, "route53:ChangeResourceRecordSets") || (length(s.condition) > 0 && alltrue([for c in s.condition :
    toset(c.values) == toset(["proxy.spin.internal"])]))])
    error_message = "the proxy may write a name other than its own"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.controlplane.statement :
      !contains(s.actions, "route53:ChangeResourceRecordSets") || (length(s.condition) > 0 && alltrue([for c in s.condition :
    toset(c.values) == toset(["cp.spin.internal"])]))])
    error_message = "the control plane may write a name other than its own"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "route53:*") && s.not_resources == toset(["arn:aws:route53:::hostedzone/Z0SPININTERNAL"])]) && anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "ec2:*Address*") && contains(s.not_resources, "arn:aws:ec2:us-east-2:123456789012:elastic-ip/eipalloc-0123456789abcdef0")])
    error_message = "the boundary lets a role write another zone, or take another address"
  }
  assert {
    condition = !anytrue([for s in data.aws_iam_policy_document.proxy.statement :
      anytrue([for a in s.actions : startswith(a, "s3:") && !contains(s.resources, "arn:aws:s3:::spin-proxy-123456789012-us-east-2") &&
        !alltrue([for r in s.resources : startswith(r, "arn:aws:s3:::spin-docs-")]) &&
        !(toset(s.actions) == toset(["s3:GetObjectVersion"]) && s.resources == toset(["arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/issuer.json", "arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/keys/*", "arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/x509-ca/*"])) &&
        !(toset(s.actions) == toset(["s3:ListBucketVersions"]) && s.resources == toset(["arn:aws:s3:::spin-volumes-123456789012-us-east-2"]) &&
    anytrue([for c in s.condition : c.variable == "s3:prefix" && toset(c.values) == toset(["identity/issuer.json", "identity/keys/*", "identity/x509-ca/*"])]))])])
    error_message = "the proxy's role reaches a bucket other than its certificates', its own document and the versions of the identity key and its CA"
  }
}

# The workspaces' identity is signed by the hosts, with a key KMS made for the control plane without
# its plaintext and opens only to a runner of this image: the control plane may make the P-384 pair
# unseen and grant it, and is denied opening it or making one it knows; it sees a data key only as
# it makes a generation's git-signing CA, which it then cannot open either; its own role grants it
# no KMS action at all; and its document names the key and the role it grants it under.
run "a_workspaces_identity_key_is_opened_only_by_an_attested_runner" {
  command = plan

  override_resource {
    target = aws_iam_role.controlplane
    values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane" }
  }

  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.identity_key.statement :
      s.effect == "Deny" || (!contains(s.actions, "kms:Decrypt") && !contains(s.actions, "kms:*")) || (
        toset(s.actions) == toset(["kms:Decrypt"]) &&
        alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-identity-keys"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:EncryptionContext:spin:purpose" && toset(c.values) == toset(["identity-issuer", "identity-ssh-ca"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR4" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr4])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR7" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr7])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR12" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr12])])
      )
    ])
    error_message = "something other than a grant's session, on a runner of this image, may open the identity key"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.identity_key.statement :
      s.effect == "Deny" && toset(s.actions) == toset(["kms:Decrypt"]) &&
      anytrue([for p in s.principals : contains(p.identifiers, "*")]) &&
    anytrue([for c in s.condition : c.test == "Null" && toset(c.values) == toset(["true"]) && startswith(c.variable, "kms:RecipientAttestation:NitroTPMPCR")])])
    error_message = "the identity key can be opened without an attestation document if a later edit of the policy allows it"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.identity_key.statement :
      s.effect == "Deny" && length(s.condition) == 0 &&
      anytrue([for p in s.principals : contains(p.identifiers, "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane")]) &&
    alltrue([for a in ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyPair", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"] : contains(s.actions, a)])])
    error_message = "the control plane's role is not denied opening the identity key, or making one it knows"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.identity_key.statement :
      s.effect == "Deny" && toset(s.actions) == toset(["kms:GenerateDataKey"]) &&
      anytrue([for p in s.principals : contains(p.identifiers, "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane")]) &&
      length(s.condition) == 1 &&
    anytrue([for c in s.condition : c.test == "StringNotEquals" && c.variable == "kms:EncryptionContext:spin:purpose" && toset(c.values) == toset(["identity-ssh-ca"])])])
    error_message = "the control plane's role is not denied a data key it sees under any context but the git-signing CA's"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.identity_key.statement :
      s.effect == "Deny" || !anytrue([for p in s.principals : contains(p.identifiers, "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane")]) || (
        toset(s.actions) == toset(["kms:GenerateDataKeyPairWithoutPlaintext"]) &&
        anytrue([for c in s.condition : c.variable == "kms:DataKeyPairSpec" && toset(c.values) == toset(["ECC_NIST_P384"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:EncryptionContext:spin:purpose" && toset(c.values) == toset(["identity-issuer"])])
        ) || (
        toset(s.actions) == toset(["kms:GenerateDataKey"]) &&
        anytrue([for c in s.condition : c.test == "StringEquals" && c.variable == "kms:EncryptionContext:spin:purpose" && toset(c.values) == toset(["identity-ssh-ca"])])
    )])
    error_message = "the control plane may do more with the identity key than make a P-384 pair unseen and a git-signing CA's seed"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.controlplane.statement :
    !anytrue([for a in s.actions : startswith(a, "kms:")])])
    error_message = "the control plane's role is granted KMS actions: what it may do with a key is the key's policy"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.identity_keys_trust.statement :
    alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])])])
    error_message = "the identity-keys role can be assumed by another than the control plane"
  }
  assert {
    condition = !anytrue([for s in data.aws_iam_policy_document.proxy.statement :
    anytrue([for a in s.actions : startswith(a, "kms:")])])
    error_message = "the proxy may use a KMS key"
  }
  assert {
    condition     = local.controlplane_document.identity.key == "arn:aws:kms:us-east-2:123456789012:key/00000000-0000-0000-0000-000000000001" && local.controlplane_document.identity.role == "arn:aws:iam::123456789012:role/spin-us-east-2-identity-keys" && length(local.controlplane_document.identity.keys) == 0
    error_message = "the control plane is not told the identity key and the role it grants it under"
  }
  assert {
    condition     = strcontains(file("${path.module}/identity.tf"), "prevent_destroy = true") && aws_kms_key.identity.enable_key_rotation
    error_message = "the identity key can be destroyed by a plan, or is never rotated"
  }
  # Every opening of the key is read from CloudTrail and held to the records of the grants, which
  # the bucket keeps past its lock.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
    toset(s.actions) == toset(["cloudtrail:LookupEvents"])])
    error_message = "the control plane cannot read every opening of the identity key"
  }
  # What a host reaches of it: its own records and the CA, written; and no role deletes the key.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.runner_scope.statement :
      toset(s.actions) == toset(["s3:GetObject", "s3:PutObject"]) &&
    contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/issued/*")])
    error_message = "a host cannot record the identities it signs"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "s3:DeleteObject") && contains(s.actions, "s3:DeleteObjectVersion") &&
      contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/issuer.json") &&
    contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/identity/keys/*")])
    error_message = "a role may delete an identity key relying parties trust"
  }
  assert {
    condition = anytrue([for r in aws_s3_bucket_lifecycle_configuration.volumes.rule :
      r.status == "Enabled" && anytrue([for f in r.filter : f.prefix == "identity/issued/"]) &&
    anytrue([for e in r.expiration : e.days > var.object_lock_days])])
    error_message = "the identity records are never expired, or asked to expire while the lock still holds them"
  }
}

# No machine but the control plane's reads its secrets: Session Manager comes with nothing else
# of SSM, and the boundary refuses the encryption key and the control plane's other secrets to
# any other role, whatever policy it is given later.
run "no_machine_reads_the_control_planes_secrets" {
  command = plan

  assert {
    condition = alltrue([for a in [aws_iam_role_policy_attachment.controlplane_ssm, aws_iam_role_policy_attachment.proxy_ssm] :
    !strcontains(a.policy_arn, "AmazonSSMManagedInstanceCore")])
    error_message = "a machine is given the managed policy that reads every parameter"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.session_manager.statement :
    alltrue([for a in s.actions : startswith(a, "ssmmessages:") || a == "ssm:UpdateInstanceInformation"])])
    error_message = "Session Manager's policy grants more of SSM than a session"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "ssm:GetParameter*") &&
      contains(s.resources, "arn:aws:ssm:us-east-2:123456789012:parameter/spin/spin/controlplane-ca") &&
      anytrue([for c in s.condition : c.test == "ArnNotEquals" && c.variable == "aws:PrincipalArn" &&
    toset(c.values) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])])])
    error_message = "a role other than the control plane's can read the CA's key"
  }
  # The installation's configuration is the same line as the CA's key: nobody else's to read.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "ssm:GetParameter*") && length(setintersection(s.resources, toset([
        "arn:aws:ssm:us-east-2:123456789012:parameter/spin/spin/controlplane-ca",
        "arn:aws:ssm:us-east-2:123456789012:parameter/spin/spin/installation",
    ]))) == 2])
    error_message = "a role other than the control plane's can read the CA's key or the installation's configuration"
  }
  # The proxy's document is an object (config.tf): it reads nothing of SSM.
  assert {
    condition     = !anytrue([for s in data.aws_iam_policy_document.proxy.statement : anytrue([for a in s.actions : startswith(a, "ssm:")])])
    error_message = "the proxy reads SSM"
  }
}

# Every installation has its collector, pinned, and every process pushes to it. Where it sends and
# with what token are the installation's, set in the dashboard: nothing of them is in the plan, the
# documents or a parameter.
run "the_collector" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_ingress_rule.collector_from_proxy.from_port == 4317 && aws_vpc_security_group_ingress_rule.collector_from_proxy.cidr_ipv4 == null
    error_message = "the collector's port is open to an address range rather than to the proxy"
  }
  assert {
    condition = (
      # The installation has one, and says nothing of which: that is the image's Alloy.
      local.controlplane_document.install.collector == {} &&
      # Declared in the installation's own configuration, not in what the control plane starts
      # on: an installation is not asked for a collector before it has one.
      local.installation.settings.telemetry_collector == "cp.spin.internal:4317" &&
      local.installation.settings.telemetry_metric_interval == "60s" &&
      !contains(keys(local.controlplane_document), "telemetry")
    )
    error_message = "the collector is pinned here, is told a backend here, or the control plane is not pointed at it"
  }
  assert {
    condition = alltrue([for d in [local.proxy_document, local.runner_document] :
    d.telemetry.enabled && d.telemetry.endpoint == "cp.spin.internal:4317" && d.telemetry.metric_interval == "60s"])
    error_message = "the proxy or the runners are not pointed at the collector"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.controlplane.statement :
      s.sid != "ItsDocumentAndSecrets" || length(s.resources) == 4
    ])
    error_message = "the control plane reads a telemetry token from SSM: it is the database's"
  }
}

# The database is on the control plane's machine, and outlives it through its archive: a bucket of
# its own, versioned, which the control plane's role alone reaches - the volumes' bucket, whose
# credentials hosts hold, never.
run "the_databases_archive" {
  command = plan

  assert {
    condition = (
      aws_s3_bucket.database.bucket == "spin-database-123456789012-us-east-2" &&
      aws_s3_bucket.database.bucket != aws_s3_bucket.volumes.bucket &&
      aws_s3_bucket.database.bucket != aws_s3_bucket.logs.bucket &&
      local.controlplane_document.database.archive.bucket == aws_s3_bucket.database.bucket &&
      local.controlplane_document.database.archive.region == "us-east-2" &&
      !contains(keys(local.controlplane_document.database.archive), "endpoint")
    )
    error_message = "the control plane is not told where its database's archive is, or it is another bucket's"
  }
  # The handover records' own bucket: named to the control plane, apart from the archive's, and
  # reached by its role alone - whoever writes who holds the database decides which machine
  # restores it.
  assert {
    condition = (
      local.controlplane_document.database.handover.bucket == aws_s3_bucket.database_handover.bucket &&
      aws_s3_bucket.database_handover.bucket != aws_s3_bucket.database.bucket &&
      anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.sid == "TheDatabasesArchiveIsTheControlPlanes" && contains(s.resources, "${aws_s3_bucket.database_handover.arn}/*")]) &&
      anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
      s.sid == "TheDatabasesHandoverObjects" && contains(s.resources, "${aws_s3_bucket.database_handover.arn}/*")])
    )
    error_message = "the database's handover records are not in a bucket of their own that the control plane is told of and alone reaches"
  }
  # Unversioned and unlocked, which is the point: every heartbeat in a versioned bucket is a
  # version kept.
  assert {
    condition     = !aws_s3_bucket.database_handover.object_lock_enabled
    error_message = "the handover bucket is under a lock, which keeps a version of every heartbeat"
  }
  assert {
    condition = (
      aws_s3_bucket_versioning.database.versioning_configuration[0].status == "Enabled" &&
      aws_s3_bucket.database.force_destroy != true &&
      anytrue([for r in aws_s3_bucket_lifecycle_configuration.database.rule : r.status == "Enabled" &&
      anytrue([for n in r.noncurrent_version_expiration : n.noncurrent_days == 8])]) &&
      anytrue([for r in aws_s3_bucket_lifecycle_configuration.database.rule : r.status == "Enabled" &&
      length(r.abort_incomplete_multipart_upload) > 0])
    )
    error_message = "a delete in the archive cannot be undone, a destroy empties it, or what it replaced is kept for ever"
  }
  # spin opens no store that is not versioned under a lock with a default retention; the lifecycle
  # asks for a replaced version only once the lock has let it go.
  assert {
    condition = (
      aws_s3_bucket.database.object_lock_enabled &&
      aws_s3_bucket_object_lock_configuration.database.rule[0].default_retention[0].mode == "GOVERNANCE" &&
      aws_s3_bucket_object_lock_configuration.database.rule[0].default_retention[0].days == 7 &&
      alltrue([for r in aws_s3_bucket_lifecycle_configuration.database.rule : alltrue([for n in r.noncurrent_version_expiration :
      n.noncurrent_days > aws_s3_bucket_object_lock_configuration.database.rule[0].default_retention[0].days])])
    )
    error_message = "the archive is not under a GOVERNANCE lock of a week, or its lifecycle expires what the lock still holds"
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.database.block_public_acls,
      aws_s3_bucket_public_access_block.database.block_public_policy,
      aws_s3_bucket_public_access_block.database.ignore_public_acls,
      aws_s3_bucket_public_access_block.database.restrict_public_buckets,
      aws_s3_bucket_ownership_controls.database.rule[0].object_ownership == "BucketOwnerEnforced",
    ])
    error_message = "the archive may be made public, or hold an object its account does not own"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.database_bucket.statement :
      s.effect == "Deny" && contains(s.actions, "s3:GetObject*") && anytrue([for c in s.condition : c.variable == "aws:SourceVpce"])]) && anytrue([for s in data.aws_iam_policy_document.database_bucket.statement :
    s.effect == "Deny" && anytrue([for c in s.condition : c.variable == "aws:SecureTransport"])])
    error_message = "the archive's objects are reached from outside the VPC's endpoint, or without TLS"
  }
  # The control plane reads, writes and deletes what it ships, lists it, and reads its versioning
  # and its lock; no version of it, and nothing of its configuration to write.
  assert {
    condition = toset(flatten([for s in data.aws_iam_policy_document.controlplane.statement : s.actions if s.effect != "Deny" && anytrue([for r in s.resources : startswith(r, "arn:aws:s3:::spin-database-")])])) == toset([
      "s3:ListBucket", "s3:GetBucketVersioning", "s3:GetBucketObjectLockConfiguration",
      "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
    ])
    error_message = "the control plane is given more or less of its database's archive than spin opens it with and ships to it"
  }
  # Whatever any other role is given later, the boundary refuses it the archive; and no role
  # erases a version of it.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "s3:*") &&
      s.resources == toset(["arn:aws:s3:::spin-database-123456789012-us-east-2", "arn:aws:s3:::spin-database-123456789012-us-east-2/*",
      "arn:aws:s3:::spin-database-handover-123456789012-us-east-2", "arn:aws:s3:::spin-database-handover-123456789012-us-east-2/*"]) &&
      anytrue([for c in s.condition : c.test == "ArnNotEquals" && c.variable == "aws:PrincipalArn" &&
    toset(c.values) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])])])
    error_message = "a role other than the control plane's can reach the database's archive"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "s3:DeleteObjectVersion") && length(s.condition) == 0 &&
    contains(s.resources, "arn:aws:s3:::spin-database-123456789012-us-east-2/*")])
    error_message = "a role can erase a version of the database's archive"
  }
  assert {
    condition = !anytrue([for d in [data.aws_iam_policy_document.proxy, data.aws_iam_policy_document.runner_scope] :
    anytrue([for s in d.statement : anytrue([for r in s.resources : startswith(r, "arn:aws:s3:::spin-database-")])])])
    error_message = "the proxy's role or the runners' credential is given the database's archive"
  }
}

# A volume's history is the HEAD its writer signed with the highest sequence among the versions
# the bucket keeps, held to who that writer is (spin F6): no role erases a version of a HEAD or of
# a writer's record, whatever it is given later, nor lifts the lock that keeps them. A runner reads
# the records, to hold a HEAD to its writer, and writes none: only the control plane says who a
# writer is.
run "a_volumes_signed_history_is_erased_by_nobody" {
  command = plan

  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && contains(s.actions, "s3:DeleteObjectVersion") && length(s.condition) == 0 &&
      contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/volumes/*/HEAD") &&
    contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/writers/*")])
    error_message = "a role can erase a version of a volume's HEAD or of a writer's record"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.effect == "Deny" && contains(s.actions, "s3:BypassGovernanceRetention") && contains(s.resources, "*")])
    error_message = "a role can lift the lock that keeps a volume's HEADs"
  }
  assert {
    condition = !anytrue([for s in data.aws_iam_policy_document.runner_scope.statement :
      anytrue([for a in s.actions : a != "s3:GetObject" && a != "s3:GetObjectVersion"]) &&
    anytrue([for r in s.resources : strcontains(r, "/writers/")])])
    error_message = "a runner can write who a writer is"
  }
}

# A runner's credential is this role narrowed by the session policy spin asks it for (spin's
# internal/storage/bucketpolicy.For), and a session grants only what both do: an
# action the session asks and the role lacks is a 403 at its first use, which no plan shows - a
# writer's record read at its version stopped the first workspace of a fresh install. The table is
# what those two functions ask, resource by resource; one of them changing is a row here.
run "a_runners_role_grants_what_its_session_asks" {
  command = plan

  assert {
    condition = alltrue([for want in [
      { r = "", a = ["s3:GetBucketVersioning", "s3:GetBucketObjectLockConfiguration", "s3:ListBucketVersions", "s3:ListBucket"] },
      { r = "/layers/*", a = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:AbortMultipartUpload"] },
      { r = "/volumes/*", a = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:AbortMultipartUpload"] },
      { r = "/writers/*", a = ["s3:GetObject", "s3:GetObjectVersion"] },
      { r = "/identity/issued/*", a = ["s3:GetObject", "s3:PutObject"] },
      { r = "/identity/x509-ca/*", a = ["s3:GetObject", "s3:PutObject"] },
      ] : alltrue([for a in want.a : anytrue([for s in data.aws_iam_policy_document.runner_scope.statement :
    contains(s.actions, a) && contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2${want.r}")])])])
    error_message = "a runner's session asks an action of the volumes' bucket its role does not grant"
  }
  # And what neither may grant: a volume's grant and its descriptor are the control plane's, denied
  # in the role as in the session, so a widened Allow in one does not reach them.
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.runner_scope.statement :
      s.effect == "Deny" && contains(s.actions, "s3:PutObject") &&
      contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/volumes/*/epoch") &&
    contains(s.resources, "arn:aws:s3:::spin-volumes-123456789012-us-east-2/volumes/*/descriptor.json")])
    error_message = "a runner's role does not deny writing a volume's grant and descriptor"
  }
}

# Every machine boots its role's image of the release: Spin OS, into which spin-boot laid that
# role's part of what the release's workflow signed, checked against its signature, whose root the
# kernel checks every block of, and which its role's Secure Boot key signed. Which image that is,
# role by role and region by region, is what the catalog says and the release signed (the spin
# provider), owned by the account that publishes them: an id anybody else owns is no image of it.
run "the_machines_boot_their_roles_image_of_the_release" {
  command = plan
  variables {
    spin_version       = "edge"
    image_ids          = {}
    image_measurements = null
  }
  override_data {
    target = data.aws_region.current
    values = { region = "us-west-2", name = "us-west-2" }
  }
  override_data {
    target = data.spin_release.this
    values = {
      release = "v20261117.01"
      images = {
        "control-plane" = { "us-west-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-west-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-west-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = [{ revision = "r1", pcr4 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr7 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr12 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        runner          = [{ revision = "r1", pcr4 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr7 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr12 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        proxy           = [{ revision = "r1", pcr4 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr7 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr12 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = {}
    }
  }

  assert {
    condition = alltrue([for role, ami in { "control-plane" = "ami-0c0c0c0c0c0c0c0c0", runner = "ami-0d0d0d0d0d0d0d0d0", proxy = "ami-0e0e0e0e0e0e0e0e0" } :
      anytrue([for f in data.aws_ami.spin_os[role].filter : f.name == "image-id" && f.values == toset([ami])])
    ])
    error_message = "an image is not the one the catalog names for its role of the release in its region"
  }
  assert {
    condition     = alltrue([for role in ["control-plane", "runner", "proxy"] : data.aws_ami.spin_os[role].owners == tolist(["277203350136"])])
    error_message = "an image the catalog names is not asked of the account that publishes Spin OS"
  }
  assert {
    condition     = aws_launch_template.controlplane.image_id == local.image["control-plane"] && aws_launch_template.proxy.image_id == local.image["proxy"]
    error_message = "a machine boots another image than its role's of the release"
  }
  assert {
    condition     = output.images["runner"].id == local.image["runner"] && output.images["runner"].root_device == "/dev/xvda"
    error_message = "the runners are not handed the runner's image of the release and its root device"
  }
  # A channel installs the release it names, and every machine is told that release.
  assert {
    condition = alltrue([for role in ["control-plane", "proxy"] :
    yamldecode(aws_s3_object.document[role].content).install.release == "v20261117.01"])
    error_message = "a machine is not told the release the channel names"
  }
  assert {
    condition     = yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.runner == [{ pcr4 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr7 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr12 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
    error_message = "a host does not join as the runner's build the catalog trusts"
  }
}

# An update moves the key before the machines. While a control plane, a proxy or a runner of the release before
# runs, that release's builds of its role are trusted beside the new one's - and no other role's - so the
# old control plane opens the database until the new one leads, and after a rollback (#193). Their
# leaving again replaces no machine.
run "an_update_trusts_the_release_still_running" {
  command = plan
  variables {
    spin_version       = "edge"
    image_ids          = {}
    image_measurements = null
  }
  override_data {
    target = data.spin_release.this
    values = {
      release = "v20261117.01"
      images = {
        "control-plane" = { "us-east-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-east-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-east-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = [{ revision = "r1", pcr4 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr7 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr12 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        runner          = [{ revision = "r1", pcr4 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr7 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr12 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        proxy           = [{ revision = "r1", pcr4 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr7 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr12 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = {}
    }
  }
  override_data {
    target = data.spin_release.running
    values = {
      release = "v20261116.01"
      images = {
        "control-plane" = { "us-east-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-east-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-east-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = [{ revision = "r1", pcr4 = "111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111", pcr7 = "111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111", pcr12 = "111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        runner          = [{ revision = "r1", pcr4 = "222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222", pcr7 = "222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222", pcr12 = "222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        proxy           = [{ revision = "r1", pcr4 = "333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333", pcr7 = "333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333", pcr12 = "333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333333", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = {}
    }
  }
  override_data {
    target = data.aws_instances.running
    values = { ids = ["i-0c", "i-0d", "i-0e"] }
  }
  override_data {
    target = data.aws_instance.running["i-0c"]
    values = { tags = { "spin:role" = "controlplane", "spin:release" = "v20261116.01" } }
  }
  override_data {
    target = data.aws_instance.running["i-0d"]
    values = { tags = { "spin:role" = "runner", "spin:release" = "v20261116.01" } }
  }
  override_data {
    target = data.aws_instance.running["i-0e"]
    values = { tags = { "spin:role" = "proxy", "spin:release" = "v20261116.01" } }
  }

  assert {
    condition     = toset(flatten([for s in data.aws_iam_policy_document.encryption_key.statement : [for c in s.condition : c.values if c.variable == "kms:RecipientAttestation:NitroTPMPCR4"] if s.effect == "Allow"])) == toset([join("", [for i in range(96) : "a"]), join("", [for i in range(96) : "1"])])
    error_message = "the control plane's key is not answered to the new release's control plane and the one still running, and to no other machine"
  }
  assert {
    condition     = [for b in yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.proxy.builds : substr(b.pcr4, 0, 1)] == ["f", "3"]
    error_message = "the proxy still running is given no token by the new control plane"
  }
  assert {
    condition = alltrue([for policy in [data.aws_iam_policy_document.volume_keys, data.aws_iam_policy_document.identity_key] :
      flatten([for s in policy.statement : [for c in s.condition : [for v in c.values : substr(v, 0, 1)] if c.variable == "kms:RecipientAttestation:NitroTPMPCR4"] if s.effect == "Allow"]) == ["b", "2"]
    ])
    error_message = "a runner still running opens no key of its workspaces, or a machine of another role does"
  }
  assert {
    condition     = output.runners.release_tag["spin:release"] == "v20261117.01"
    error_message = "the runners module is not told the release its machines are of"
  }
  assert {
    condition     = [for b in yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.runner : "${substr(b.pcr4, 0, 1)} ${b.statement} ${b.bundle}"] == ["b c3RhdGVtZW50 eyJzaWduZWQiOjF9", "2 c3RhdGVtZW50 eyJzaWduZWQiOjF9"]
    error_message = "a runner still running is refused by the new control plane, or its writes carry nothing its release signed"
  }
  assert {
    condition = aws_launch_template.controlplane.tag_specifications[0].tags["spin:starts-on"] == sha256(join("\n", [yamlencode(merge(local.controlplane_document, {
      host_attestation = merge(local.controlplane_document.host_attestation, { runner = local.signed_of["runner"], proxy = { principal = local.proxy_role_arn, builds = [{ for k in ["pcr4", "pcr7", "pcr12"] : k => join("", [for i in range(96) : "f"]) }] } })
    })), yamlencode(local.installation)]))
    error_message = "the control plane is replaced again once the old runner and proxy are gone and their builds leave the document"
  }
  # What the next update finds them by.
  assert {
    condition     = alltrue([for t in [aws_launch_template.controlplane, aws_launch_template.proxy] : t.tag_specifications[0].tags["spin:release"] == "v20261117.01"])
    error_message = "a machine does not say the release it is of, so the next update trusts it no longer"
  }
}

# A release with no image in the region is refused at plan, naming where it has one.
run "a_release_with_no_image_here_is_refused" {
  command = plan
  variables {
    # The catalog has it in us-west-2; the tests' region is us-east-2.
    spin_version       = "v20261117.01"
    image_ids          = {}
    image_measurements = null
  }
  override_data {
    target = data.spin_release.this
    values = {
      release = "v20261117.01"
      images = {
        "control-plane" = { "us-west-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-west-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-west-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = [{ revision = "r1", pcr4 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr7 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr12 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        runner          = [{ revision = "r1", pcr4 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr7 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr12 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        proxy           = [{ revision = "r1", pcr4 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr7 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr12 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = {}
    }
  }
  expect_failures = [data.aws_ami.spin_os]
}

# Images of your own name their release outright: a channel moves, and a document naming one would
# name no release a machine could check itself against.
run "images_of_your_own_name_a_release" {
  command = plan
  variables {
    spin_version = "edge"
  }
  expect_failures = [var.spin_version]
}

# Images of your own are three, one per role, or none: one image for every machine would boot a
# runner under the control plane's Secure Boot key.
run "images_of_your_own_are_one_per_role" {
  command = plan
  variables {
    image_ids = { "control-plane" = "ami-0123456789abcdef0" }
  }
  expect_failures = [var.image_ids]
}

# The control plane's key is answered to nothing but an attested control plane: the KMS key agrees
# keys and does nothing else, the only statement that lets anything ask is the control plane's role
# with this image's PCRs, the account keeps the key without using it, and whatever a later edit
# allows is refused without an attestation document.
run "the_key_is_answered_only_to_an_attested_control_plane" {
  command = plan

  override_resource {
    target = aws_iam_role.controlplane
    values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane" }
  }

  assert {
    condition     = aws_kms_key.encryption.customer_master_key_spec == "ECC_NIST_P256" && aws_kms_key.encryption.key_usage == "KEY_AGREEMENT"
    error_message = "the encryption key's KMS key is not a P-256 key-agreement key"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.encryption_key.statement :
      s.effect == "Deny" || (!contains(s.actions, "kms:DeriveSharedSecret") && !contains(s.actions, "kms:*")) || (
        toset(s.actions) == toset(["kms:DeriveSharedSecret"]) &&
        alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR4" && toset(c.values) == toset([var.image_measurements["control-plane"][0].pcr4])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR7" && toset(c.values) == toset([var.image_measurements["control-plane"][0].pcr7])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR12" && toset(c.values) == toset([var.image_measurements["control-plane"][0].pcr12])]) &&
        anytrue([for c in s.condition : c.variable == "kms:KeyAgreementAlgorithm" && toset(c.values) == toset(["ECDH"])])
      )
    ])
    error_message = "something other than the control plane's role, with this image's PCRs, may agree the key"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.encryption_key.statement :
      s.effect == "Deny" && toset(s.actions) == toset(["kms:DeriveSharedSecret"]) &&
      anytrue([for p in s.principals : contains(p.identifiers, "*")]) &&
    anytrue([for c in s.condition : c.test == "Null" && toset(c.values) == toset(["true"]) && startswith(c.variable, "kms:RecipientAttestation:NitroTPMPCR")])])
    error_message = "the key can be agreed without an attestation document if a later edit of its policy allows it"
  }
  assert {
    condition     = strcontains(file("${path.module}/attested_key.tf"), "prevent_destroy = true")
    error_message = "the encryption key's KMS key can be destroyed by a plan, and with it the installation"
  }
}

# The control plane is told the runner's build a host may join as - this release's, never the
# control plane's own - and nothing else.
# A volume's key is opened only by the volume-keys role - a grant's session - for the owner its
# session is tagged with, and only answered to a runner of this release's image. The control plane
# makes keys it does not see, sees only what it seals itself, checks a key only under this same key,
# and decrypts nothing, attested or not; whatever a later edit allows is refused without an
# attestation document. The role is the control plane's alone to assume, tagged with an owner and
# nothing else, and the control plane is told the key and the role.
run "a_teams_secret_is_read_only_as_the_team" {
  command = plan

  override_resource {
    target = aws_iam_role.controlplane
    values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane" }
  }

  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.team_secrets_trust.statement :
      alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])]) &&
      anytrue([for c in s.condition : c.test == "Null" && c.variable == "aws:RequestTag/spin-team-id" && toset(c.values) == toset(["false"])]) &&
    anytrue([for c in s.condition : c.variable == "aws:TagKeys" && toset(c.values) == toset(["spin-team-id"])])])
    error_message = "the team-secrets role can be assumed by another, or without a team, or with other tags"
  }
  assert {
    condition = length(data.aws_iam_policy_document.team_secrets.statement) == 2 && alltrue([for s in data.aws_iam_policy_document.team_secrets.statement :
      (toset(s.actions) == toset(["secretsmanager:GetSecretValue"]) &&
      anytrue([for c in s.condition : c.test == "StringEquals" && c.variable == "secretsmanager:ResourceTag/spin-team-id" && toset(c.values) == toset(["$${aws:PrincipalTag/spin-team-id}"])])) ||
      (toset(s.actions) == toset(["ssm:GetParameter"]) &&
    anytrue([for c in s.condition : c.test == "StringEquals" && c.variable == "ssm:ResourceTag/spin-team-id" && toset(c.values) == toset(["$${aws:PrincipalTag/spin-team-id}"])]))])
    error_message = "a team's session reads a secret or a parameter not tagged with its team, or does more than read"
  }
  assert {
    condition     = local.installation.settings.team_secrets_role == "arn:aws:iam::123456789012:role/spin-us-east-2-team-secrets"
    error_message = "the control plane is not told the role it reads a team's secret under"
  }
}

run "a_volumes_key_is_opened_only_by_an_attested_runner" {
  command = plan

  override_resource {
    target = aws_iam_role.controlplane
    values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane" }
  }

  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.volume_keys.statement :
      s.effect == "Deny" || (!contains(s.actions, "kms:Decrypt") && !contains(s.actions, "kms:*")) || (
        toset(s.actions) == toset(["kms:Decrypt"]) &&
        alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-volume-keys"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:EncryptionContext:spin:owner" && toset(c.values) == toset(["$${aws:PrincipalTag/spin:owner}"])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR4" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr4])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR7" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr7])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR12" && toset(c.values) == toset([var.image_measurements["runner"][0].pcr12])])
      )
    ])
    error_message = "something other than a grant's session, for its own owner, on a runner of this image, may decrypt a volume's key"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.volume_keys.statement :
      s.effect == "Deny" && toset(s.actions) == toset(["kms:Decrypt"]) &&
      anytrue([for p in s.principals : contains(p.identifiers, "*")]) &&
    anytrue([for c in s.condition : c.test == "Null" && toset(c.values) == toset(["true"]) && startswith(c.variable, "kms:RecipientAttestation:NitroTPMPCR")])])
    error_message = "a volume's key can be decrypted without an attestation document if a later edit of the policy allows it"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.volume_keys.statement :
      s.effect == "Deny" && toset(s.actions) == toset(["kms:Decrypt"]) && length(s.condition) == 0 &&
    anytrue([for p in s.principals : contains(p.identifiers, "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane")])])
    error_message = "the control plane's role is not denied decrypting a volume's key"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.volume_keys.statement :
      s.effect == "Deny" || !contains(s.actions, "kms:GenerateDataKey") ||
    anytrue([for c in s.condition : c.variable == "kms:EncryptionContext:spin:held" && toset(c.values) == toset(["true"])])])
    error_message = "the control plane may see a key that is not one it seals itself"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.volume_keys.statement :
      s.effect == "Deny" || (!contains(s.actions, "kms:ReEncryptFrom") && !contains(s.actions, "kms:ReEncryptTo")) ||
    anytrue([for c in s.condition : c.variable == "kms:ReEncryptOnSameKey" && toset(c.values) == toset(["true"])])])
    error_message = "a volume's key may be re-encrypted onto another key"
  }
  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.volume_keys_trust.statement :
      alltrue([for p in s.principals : toset(p.identifiers) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])]) &&
      anytrue([for c in s.condition : c.test == "Null" && c.variable == "aws:RequestTag/spin:owner" && toset(c.values) == toset(["false"])]) &&
    anytrue([for c in s.condition : c.variable == "aws:TagKeys" && toset(c.values) == toset(["spin:owner"])])])
    error_message = "the volume-keys role can be assumed by another, or without a grant's owner, or with other tags"
  }
  assert {
    condition     = local.controlplane_document.volume_keys == { key = "arn:aws:kms:us-east-2:123456789012:key/volumes", role = "arn:aws:iam::123456789012:role/spin-us-east-2-volume-keys" }
    error_message = "the control plane is not told the volumes' key and the role it grants them under"
  }
  assert {
    condition     = strcontains(file("${path.module}/volume_keys.tf"), "prevent_destroy = true") && aws_kms_key.volumes.enable_key_rotation
    error_message = "the volumes' KMS key can be destroyed by a plan, or is never rotated"
  }
}

run "a_host_joins_only_as_the_runners_build" {
  command = plan

  assert {
    condition     = yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.runner == var.image_measurements["runner"]
    error_message = "the control plane is told other builds than the runner's a host may join as, or not what its release signed of it"
  }
}

# The control plane records its own key as a writer of volumes with its own build and what its
# release signed of it: the control plane's image's, and no other role's.
run "the_control_plane_writes_as_its_own_signed_build" {
  command = plan

  assert {
    condition     = yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.control_plane == var.image_measurements["control-plane"]
    error_message = "the control plane is told another build than its own, or not what its release signed of it"
  }
}

# Images of your own whose writers' builds come with no statement their publisher signed are
# refused at plan: no verifier would believe what their machines write.
run "a_writers_build_with_no_statement_is_refused" {
  command = plan
  variables {
    image_measurements = {
      "control-plane" = [{
        pcr4  = "444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7  = "777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12 = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      }]
      runner = [{
        pcr4  = "aaaa44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7  = "aaaa77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12 = "aaaacccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      }]
      proxy = [{
        pcr4  = "bbbb44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7  = "bbbb77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12 = "bbbbcccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      }]
    }
  }
  expect_failures = [var.image_measurements]
}

# The control plane is told the proxy's role and build, which the proxy proves for its token - its
# own role and image, never a runner's - and the proxy is told whom it proves it to.
run "the_proxy_proves_it_is_the_proxys_build" {
  command = plan

  assert {
    condition = yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.proxy == {
      principal = "arn:aws:iam::123456789012:role/spin-us-east-2-proxy"
      builds    = [for b in var.image_measurements["proxy"] : { for pcr in ["pcr4", "pcr7", "pcr12"] : pcr => b[pcr] }]
    }
    error_message = "the control plane is told another role or build than the proxy's for the proxy's token"
  }
  assert {
    condition     = yamldecode(aws_s3_object.document["proxy"].content).install.join == { audience = local.join_audience }
    error_message = "the proxy is not told the installation it proves it is the proxy to"
  }
}

# A release whose runner's image has no measurements, with none given, is refused at plan: no host
# of it could join.
run "a_release_with_no_runner_measurements_is_refused" {
  command = plan
  variables {
    image_measurements = null
  }
  expect_failures = [data.aws_ami.spin_os, aws_kms_key.encryption]
}

# A release with no build the catalog trusts is refused at plan: a machine of it could not attest,
# and its control plane would come up with no key.
run "a_release_with_no_trusted_build_is_refused" {
  command = plan
  variables {
    spin_version       = "v20261117.01"
    image_ids          = {}
    image_measurements = null
  }
  override_data {
    target = data.aws_region.current
    values = { region = "us-west-2", name = "us-west-2" }
  }
  override_data {
    target = data.spin_release.this
    values = {
      release = "v20261117.01"
      images = {
        "control-plane" = { "us-west-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-west-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-west-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = []
        runner          = []
        proxy           = [{ revision = "r1", pcr4 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr7 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr12 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = {}
    }
  }
  expect_failures = [aws_kms_key.encryption, data.aws_ami.spin_os]
}

# A release whose newest build of an image the catalog has revoked, signed, is not installed: the
# plan stops, saying which image and why, before anything of it is made.
run "a_release_the_catalog_revoked_is_not_installed" {
  command = plan
  variables {
    spin_version       = "v20261117.01"
    image_ids          = {}
    image_measurements = null
  }
  override_data {
    target = data.aws_region.current
    values = { region = "us-west-2", name = "us-west-2" }
  }
  override_data {
    target = data.spin_release.this
    values = {
      release = "v20261117.01"
      images = {
        "control-plane" = { "us-west-2" = "ami-0c0c0c0c0c0c0c0c0" }
        runner          = { "us-west-2" = "ami-0d0d0d0d0d0d0d0d0" }
        proxy           = { "us-west-2" = "ami-0e0e0e0e0e0e0e0e0" }
      }
      revisions = { "control-plane" = "r1", runner = "r1", proxy = "r1" }
      builds = {
        "control-plane" = [{ revision = "r1", pcr4 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr7 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", pcr12 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        runner          = [{ revision = "r1", pcr4 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr7 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", pcr12 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
        proxy           = [{ revision = "r1", pcr4 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr7 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", pcr12 = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", statement = "c3RhdGVtZW50", bundle = "eyJzaWduZWQiOjF9" }]
      }
      revoked = { runner = "CVE-2026-0001 in sshd" }
    }
  }
  expect_failures = [aws_kms_key.encryption]
}

# Every ARN is of the provider's partition, so the module runs in GovCloud and China as it does
# in aws.
run "the_arns_are_the_partitions" {
  command = plan
  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-us-gov" }
  }

  assert {
    condition = (
      local.controlplane_role_arn == "arn:aws-us-gov:iam::123456789012:role/spin-us-east-2-controlplane" &&
      anytrue([for s in data.aws_iam_policy_document.boundary.statement : s.sid == "OnlyTheRunnersRoleIsPassed" &&
      alltrue([for r in s.not_resources : startswith(r, "arn:aws-us-gov:iam:")])]) &&
      anytrue([for s in data.aws_iam_policy_document.boundary.statement : s.sid == "OnlyTheProxysAddress" &&
      alltrue([for r in s.not_resources : startswith(r, "arn:aws-us-gov:ec2:")])])
    )
    error_message = "an ARN this module spells is of another partition than the provider's"
  }
  # An ARN spelled with the partition written out is one the assertion above misses until it is
  # among those it names; none is.
  assert {
    condition     = alltrue([for f in fileset(path.module, "*.tf") : !strcontains(file("${path.module}/${f}"), "\"arn:aws:")])
    error_message = "a file spells an ARN in the aws partition: it is local.arn"
  }
}

# A Local Zone or a Wavelength Zone the account opted into is not one the installation's subnets go in.
run "the_subnets_are_in_the_regions_own_zones" {
  command = plan

  assert {
    condition     = anytrue([for f in data.aws_availability_zones.available.filter : f.name == "opt-in-status" && f.values == toset(["opt-in-not-required"])])
    error_message = "a subnet may be made in a zone the account opted into, where none of the machines exist"
  }
}

run "a_vpc_range_the_subnets_do_not_fit_is_refused" {
  command = plan
  variables {
    vpc_cidr = "10.42.0.0/20"
  }
  expect_failures = [var.vpc_cidr]
}

# A VPC outside the private ranges a runner keeps its workspaces from is one they reach, the
# control plane's address among it (spin-stack/spin#3356): refused at plan, and one inside a
# range other than the default's planned.
run "a_vpc_outside_the_private_ranges_is_refused" {
  command = plan
  variables {
    vpc_cidr = "52.42.0.0/16"
  }
  expect_failures = [var.vpc_cidr]
}

run "a_vpc_at_the_edge_of_a_private_range_is_refused" {
  command = plan
  variables {
    vpc_cidr = "172.32.0.0/16"
  }
  expect_failures = [var.vpc_cidr]
}

run "a_vpc_in_a_private_range_is_planned" {
  command = plan
  variables {
    vpc_cidr = "172.31.0.0/16"
  }
  assert {
    condition     = aws_vpc.this.cidr_block == "172.31.0.0/16"
    error_message = "a VPC in 172.16.0.0/12 was not the one planned"
  }
}

run "the_logs" {
  command = plan

  assert {
    condition     = aws_flow_log.vpc[0].traffic_type == "ALL" && aws_cloudwatch_log_group.flow[0].retention_in_days == 30
    error_message = "the flow log is not every connection, or is kept for ever"
  }
}

# The bill is read and never written: the control plane may ask what the installation cost and is
# forecast to, and see its budget, and nothing more of Cost Explorer or Budgets. The budget is over
# the installation's own tag, and tells who it names past 80 % and 100 %, and when 100 % is
# forecast.
run "the_bill_is_read_and_never_written" {
  command = plan
  variables {
    monthly_budget_usd = 500
    budget_emails      = ["ops@example.com"]
  }

  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.controlplane.statement : alltrue([for a in s.actions :
      (!startswith(a, "ce:") || contains(["ce:GetCostAndUsage", "ce:GetCostForecast"], a)) &&
    (!startswith(a, "budgets:") || a == "budgets:ViewBudget")])])
    error_message = "the control plane may change the bill's budgets or cost categories, not only read them"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
    contains(s.actions, "ce:GetCostAndUsage") && contains(s.actions, "ce:GetCostForecast")])
    error_message = "the control plane cannot read the bill"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
    contains(s.actions, "budgets:ViewBudget")])
    error_message = "the control plane cannot see the installation's budget"
  }
  assert {
    condition = (aws_budgets_budget.monthly[0].limit_amount == "500" && aws_budgets_budget.monthly[0].time_unit == "MONTHLY" &&
    alltrue([for f in aws_budgets_budget.monthly[0].cost_filter : f.name == "TagKeyValue" && alltrue([for v in f.values : startswith(v, "user:spin:installation$")])]))
    error_message = "the budget is not the month's, of the installation's own tag"
  }
  assert {
    condition = (toset([for n in aws_budgets_budget.monthly[0].notification : "${n.notification_type}:${n.threshold}"]) == toset(["ACTUAL:80", "ACTUAL:100", "FORECASTED:100"]) &&
    alltrue([for n in aws_budgets_budget.monthly[0].notification : n.subscriber_email_addresses == toset(["ops@example.com"])]))
    error_message = "the budget does not tell who it names at 80 % and 100 %, and when 100 % is forecast"
  }
}

# The bill's S3 is told apart by bucket: the disks' is shared out to each volume by its bytes, and
# the rest is the platform's. A bucket with no role, or the volumes' role on another, would put
# one's cost on the other.
run "every_bucket_is_billed_by_its_role" {
  command = plan

  assert {
    condition = (aws_s3_bucket.volumes.tags["spin:role"] == "volumes" &&
      aws_s3_bucket.database.tags["spin:role"] == "database" &&
      aws_s3_bucket.logs.tags["spin:role"] == "logs" &&
    aws_s3_bucket.certificates.tags["spin:role"] == "certificates")
    error_message = "a bucket is not tagged with its role, and its cost is not told apart"
  }
}

# Everything else this module makes that the bill charges for carries its role, so spin says what
# the installation costs with nobody working by role: one that carries none is said as untagged,
# and a log group, a key or an address untagged was a cost nobody could put a name to. Free
# resources - the VPC and its parts, roles, the gateway endpoint - carry none and are not here.
run "every_billed_resource_is_billed_by_its_role" {
  command = plan

  variables {
    dns_query_logs = true
  }

  assert {
    condition = alltrue([for billed in [
      [aws_cloudwatch_log_group.boot.tags, "logs"],
      [aws_cloudwatch_log_group.flow[0].tags, "logs"],
      [aws_flow_log.vpc[0].tags, "logs"],
      [aws_cloudwatch_log_group.resolver[0].tags, "logs"],
      [aws_route53_resolver_query_log_config.this[0].tags, "logs"],
      [aws_eip.proxy.tags, "proxy"],
      [aws_route53_zone.internal.tags, "dns"],
      [aws_route53_zone.public.tags, "dns"],
      [aws_cloudtrail.calls.tags, "calls"],
      [aws_sns_topic.security.tags, "calls"],
      [aws_route53_health_check.controlplane.tags, "alerts"],
      [aws_sns_topic.controlplane_down.tags, "alerts"],
      [aws_cloudwatch_metric_alarm.controlplane_unreachable.tags, "alerts"],
      [aws_cloudwatch_metric_alarm.controlplane_machine.tags, "alerts"],
      [aws_s3_bucket.calls.tags, "calls"],
      [aws_kms_key.encryption.tags, "controlplane"],
      [aws_ssm_parameter.installation.tags, "controlplane"],
      [aws_kms_key.identity.tags, "identity"],
      [aws_kms_key.volumes.tags, "volumes"],
      [aws_s3_bucket.documents.tags, "documents"],
      [aws_s3_bucket.database_handover.tags, "database-handover"],
    ] : lookup(billed[0], "spin:role", "") == billed[1]])
    error_message = "a billed resource is not tagged with its role, and its cost is said as untagged"
  }

  # A machine's and its disk's cost is the instance's and the volume's, which carry the role from
  # launch; the template's own tags are not billed.
  assert {
    condition = flatten([for t in [aws_launch_template.controlplane, aws_launch_template.proxy] : [
      for s in t.tag_specifications : lookup(s.tags, "spin:role", "") if contains(["instance", "volume"], s.resource_type)
    ]]) == ["controlplane", "controlplane", "proxy", "proxy"]
    error_message = "the control plane's or the proxy's machine or disk is not tagged with its role"
  }
}

run "the_control_plane_is_told_its_scope_and_its_budget" {
  command = plan
  variables {
    monthly_budget_usd = 500
  }

  assert {
    condition     = local.installation.settings.bill_scope == local.name
    error_message = "the control plane reads the bill of something other than what carries its own tag"
  }
  assert {
    condition     = local.installation.settings.bill_budget == "arn:aws:budgets::123456789012:budget/${local.name}-monthly" && aws_budgets_budget.monthly[0].name == "${local.name}-monthly"
    error_message = "the control plane is told a budget other than the installation's"
  }
}

run "no_budget_unless_one_is_named" {
  command = plan

  assert {
    condition     = !contains(keys(local.installation.settings), "bill_budget")
    error_message = "the control plane is told of a budget nobody named"
  }

  assert {
    condition     = length(aws_budgets_budget.monthly) == 0
    error_message = "a budget was made where none was named"
  }
  assert {
    condition = !anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
    contains(s.actions, "budgets:ViewBudget")])
    error_message = "the control plane is let see a budget that does not exist"
  }
}

# A release whose newest build of an image of your own is marked revoked is not installed: the plan stops, saying which image and why, before anything of it is made - and with no
# other build of the runner's, no host of it could join either.
run "a_revoked_release_is_not_installed" {
  command = plan
  variables {
    image_measurements = {
      "control-plane" = [{
        pcr4      = "444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7      = "777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12     = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
        statement = "Y29udHJvbC1wbGFuZSBzdGF0ZW1lbnQ="
        bundle    = "eyJzaWduZWQiOiJjb250cm9sLXBsYW5lIn0="
      }]
      runner = [{
        pcr4      = "aaaa44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7      = "aaaa77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12     = "aaaacccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
        statement = "cnVubmVyIHN0YXRlbWVudA=="
        bundle    = "eyJzaWduZWQiOiJydW5uZXIifQ=="
        revoked   = "CVE-2026-0001 in sshd"
      }]
      proxy = [{
        pcr4  = "bbbb44444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7  = "bbbb77777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12 = "bbbbcccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      }]
    }
  }
  expect_failures = [aws_kms_key.encryption, data.aws_ami.spin_os]
}

# A release built again keeps its earlier builds trusted until one is revoked: the control plane's
# key is agreed with a machine of either of its builds, each by its own three PCRs together; a
# runner of a revoked build opens no volume, joins as nothing, and does not stop the release
# installing while its newest build is not revoked.
run "every_build_not_revoked_is_trusted" {
  command = plan
  variables {
    image_measurements = {
      "control-plane" = [
        {
          pcr4      = "d14444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
          pcr7      = "d17777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
          pcr12     = "d1cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
          statement = "c3RhdGVtZW50"
          bundle    = "eyJzaWduZWQiOjF9"
        },
        {
          pcr4      = "d24444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
          pcr7      = "d27777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
          pcr12     = "d2cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
          statement = "c3RhdGVtZW50"
          bundle    = "eyJzaWduZWQiOjF9"
        },
      ]
      runner = [
        {
          pcr4      = "e14444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
          pcr7      = "e17777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
          pcr12     = "e1cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
          statement = "c3RhdGVtZW50"
          bundle    = "eyJzaWduZWQiOjF9"
          revoked   = "CVE-2026-0001 in sshd"
        },
        {
          pcr4      = "e24444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
          pcr7      = "e27777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
          pcr12     = "e2cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
          statement = "c3RhdGVtZW50"
          bundle    = "eyJzaWduZWQiOjF9"
        },
      ]
      proxy = [{
        pcr4  = "f14444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444444"
        pcr7  = "f17777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777777"
        pcr12 = "f1cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
      }]
    }
  }

  assert {
    condition = length([for s in data.aws_iam_policy_document.encryption_key.statement : s if s.effect == "Allow" && contains(s.actions, "kms:DeriveSharedSecret")]) == 2 && alltrue([
      for b in var.image_measurements["control-plane"] : anytrue([for s in data.aws_iam_policy_document.encryption_key.statement :
        s.effect == "Allow" && contains(s.actions, "kms:DeriveSharedSecret") &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR4" && toset(c.values) == toset([b.pcr4])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR7" && toset(c.values) == toset([b.pcr7])]) &&
        anytrue([for c in s.condition : c.variable == "kms:RecipientAttestation:NitroTPMPCR12" && toset(c.values) == toset([b.pcr12])])
      ])
    ])
    error_message = "the control plane's key is not agreed with each of its builds alone, by that build's three PCRs"
  }
  assert {
    condition = alltrue([for doc in [data.aws_iam_policy_document.volume_keys, data.aws_iam_policy_document.identity_key] :
      length([for s in doc.statement : s if s.effect == "Allow" && contains(s.actions, "kms:Decrypt") &&
      anytrue([for c in s.condition : startswith(c.variable, "kms:RecipientAttestation:NitroTPMPCR")])]) == 1 &&
      !anytrue([for s in doc.statement : anytrue([for c in s.condition : contains(c.values, var.image_measurements["runner"][0].pcr4)])])
    ])
    error_message = "a runner of a revoked build may open a volume's key or the identity key"
  }
  assert {
    condition     = yamldecode(aws_s3_object.document["control-plane"].content).host_attestation.runner == [{ for k in ["pcr4", "pcr7", "pcr12", "statement", "bundle"] : k => var.image_measurements["runner"][1][k] }]
    error_message = "a host may join as a revoked build of the runner's image"
  }
}

# The control plane reads CloudTrail and writes none of it: a deny on the read would win over its
# grant, and the identity key's audit would fail on AWS alone.
run "the_boundary_leaves_cloudtrails_reads" {
  command = plan

  assert {
    condition = alltrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect != "Deny" || alltrue([for a in s.actions :
        !contains(["cloudtrail:*", "cloudtrail:Lookup*", "cloudtrail:LookupEvents"], a)
    ])])
    error_message = "the boundary denies what the control plane's policy grants of CloudTrail"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.effect == "Deny" && s.resources == toset(["*"]) && length(s.condition) == 0 &&
      length(setintersection(s.actions, ["cloudtrail:Stop*", "cloudtrail:Delete*", "cloudtrail:Update*", "cloudtrail:Put*", "events:*", "sns:*"])) == 6
    ])
    error_message = "a role of the installation can silence what reports it"
  }
}

# Someone is told when the control plane's role starts a machine, and only then.
run "the_control_plane_starting_a_machine_is_told" {
  command = plan

  override_resource {
    target = aws_iam_role.controlplane
    values = { arn = "arn:aws:iam::123456789012:role/spin-us-east-2-controlplane" }
  }

  variables {
    security_emails = ["security@example.com"]
  }

  assert {
    condition = (
      jsondecode(aws_cloudwatch_event_rule.controlplane_starts_a_machine.event_pattern).detail.eventName[0] == "RunInstances" &&
      length(jsondecode(aws_cloudwatch_event_rule.controlplane_starts_a_machine.event_pattern).detail.errorCode) == 1 &&
      jsondecode(aws_cloudwatch_event_rule.controlplane_starts_a_machine.event_pattern).detail.userIdentity.sessionContext.sessionIssuer.arn[0] == aws_iam_role.controlplane.arn
    )
    error_message = "the rule does not read a RunInstances that succeeded"
  }
  # EventBridge takes 64 characters, and the longest name and region make the prefix 41.
  assert {
    condition     = length(aws_cloudwatch_event_rule.controlplane_starts_a_machine.name) - length(local.iam_name) <= 64 - 41
    error_message = "the rule's name does not fit an installation of the longest name"
  }
  assert {
    condition     = aws_cloudtrail.calls.is_multi_region_trail == false && one(aws_cloudtrail.calls.event_selector).read_write_type == "WriteOnly"
    error_message = "the trail records more than the rule reads, and is billed for it where another trail exists"
  }
  assert {
    condition     = length(aws_sns_topic_subscription.security) == 1
    error_message = "the addresses given are not told"
  }
}

# Something outside the control plane says it is down: whoever security_emails names is mailed
# when no control plane answers through the proxy, and when its machine fails, and again when
# either is back.
run "a_control_plane_that_is_down_is_told" {
  command = plan

  override_resource {
    target = aws_sns_topic.security
    values = { arn = "arn:aws:sns:us-east-2:123456789012:spin-us-east-2-security" }
  }
  override_resource {
    target = aws_sns_topic.controlplane_down
    values = { arn = "arn:aws:sns:us-east-1:123456789012:spin-us-east-2-controlplane-down" }
  }

  variables {
    security_emails = ["security@example.com"]
  }

  assert {
    condition = (
      aws_route53_health_check.controlplane.fqdn == "app.example.com" &&
      aws_route53_health_check.controlplane.type == "HTTPS" &&
      aws_route53_health_check.controlplane.resource_path == "/ready"
    )
    error_message = "the health check does not ask the control plane's readiness through the proxy"
  }
  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.proxy_https_health_checks) == 0
    error_message = "a proxy open to everyone is given a rule of the checkers' own"
  }
  # The health check's metric is in us-east-1 alone, and the alarm's topic has to be in its region.
  assert {
    condition = (
      aws_cloudwatch_metric_alarm.controlplane_unreachable.region == "us-east-1" &&
      aws_cloudwatch_metric_alarm.controlplane_unreachable.metric_name == "HealthCheckStatus" &&
      aws_cloudwatch_metric_alarm.controlplane_unreachable.alarm_actions == toset([aws_sns_topic.controlplane_down.arn]) &&
      aws_cloudwatch_metric_alarm.controlplane_unreachable.ok_actions == toset([aws_sns_topic.controlplane_down.arn]) &&
      aws_sns_topic.controlplane_down.region == "us-east-1"
    )
    error_message = "the health check's alarm is not in us-east-1, or does not mail a topic there when it fails and recovers"
  }
  assert {
    condition     = [for s in aws_sns_topic_subscription.controlplane_down : s.endpoint] == ["security@example.com"]
    error_message = "the addresses given are not told that the control plane is down"
  }
  assert {
    condition = (
      aws_cloudwatch_metric_alarm.controlplane_machine.metric_name == "StatusCheckFailed" &&
      aws_cloudwatch_metric_alarm.controlplane_machine.dimensions == tomap({ AutoScalingGroupName = aws_autoscaling_group.controlplane.name }) &&
      aws_cloudwatch_metric_alarm.controlplane_machine.alarm_actions == toset([aws_sns_topic.security.arn]) &&
      aws_cloudwatch_metric_alarm.controlplane_machine.ok_actions == toset([aws_sns_topic.security.arn])
    )
    error_message = "the control plane's machine failing its status checks does not mail the security topic when it fails and recovers"
  }
}

# A proxy closed to all but a list of networks still answers Route 53's checkers, or the health
# check fails for an installation that serves.
run "a_proxy_closed_to_others_is_still_checked" {
  command = plan

  variables {
    proxy_allowed_cidrs = ["203.0.113.0/24"]
  }

  assert {
    condition     = toset([for r in aws_vpc_security_group_ingress_rule.proxy_https_health_checks : r.cidr_ipv4]) == toset(["15.177.0.0/18", "54.243.31.192/26"])
    error_message = "the proxy does not let Route 53's checkers in"
  }
  assert {
    condition     = alltrue([for r in aws_vpc_security_group_ingress_rule.proxy_https_health_checks : r.from_port == 443 && r.to_port == 443])
    error_message = "the checkers' rule on the proxy opens more than 443"
  }
}

# A role writes only its own role's boots: a runner's credential, taken off a machine a tenant
# escaped, says nothing in the control plane's or the proxy's.
run "a_role_writes_only_its_own_boots" {
  command = plan

  assert {
    condition = alltrue([for r, d in data.aws_iam_policy_document.boot_log :
      d.statement[0].resources == toset(["arn:aws:logs:us-east-2:123456789012:log-group:/spin/spin/boot:log-stream:${r}/*"])
    ])
    error_message = "a role's boot log policy reaches streams other than its own role's"
  }
}

# A database its owner runs (database.tf), as the account would answer for it: the region's RDS CA
# bundle, an Aurora cluster's writer and the secret RDS keeps its master user's password in, and an
# existing cluster's secret under a key of the account's own.
override_data {
  target = data.http.rds_ca
  values = { status_code = 200, response_body = "-----BEGIN CERTIFICATE-----\nAmazon RDS us-east-2 Root CA ECC384 G1\n-----END CERTIFICATE-----\n" }
}

override_resource {
  target = aws_kms_key.database
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/database" }
}

override_resource {
  target = aws_rds_cluster.database
  values = {
    endpoint           = "spin-database.cluster-c0spin.us-east-2.rds.amazonaws.com"
    master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:us-east-2:123456789012:secret:rds!cluster-0spin-AbC123", kms_key_id = "arn:aws:kms:us-east-2:123456789012:key/database", secret_status = "active" }]
  }
}

override_data {
  target = data.aws_secretsmanager_secret.existing
  values = { arn = "arn:aws:secretsmanager:us-east-2:123456789012:secret:spin/database-XyZ789", kms_key_id = "alias/spin-database" }
}

override_data {
  target = data.aws_kms_key.existing_secret
  values = { arn = "arn:aws:kms:us-east-2:123456789012:key/existing" }
}

# By default the database is the control plane's own: nothing of a cluster is made, read or granted.
run "the_database_is_the_control_planes_own_by_default" {
  command = plan

  assert {
    condition = (
      length(aws_rds_cluster.database) == 0 && length(aws_rds_cluster_instance.database) == 0 &&
      length(aws_security_group.database) == 0 && length(aws_kms_key.database) == 0 &&
      length(data.http.rds_ca) == 0 && length(aws_s3_object.database_ca) == 0 &&
      output.database == null
    )
    error_message = "an installation that did not ask for a database of its owner's makes, reads or names one"
  }
  assert {
    condition = !anytrue([for d in [data.aws_iam_policy_document.controlplane, data.aws_iam_policy_document.boundary] :
    anytrue([for s in d.statement : startswith(s.sid, "ItsDatabases") || s.sid == "TheDatabasesSecretIsTheControlPlanes"])])
    error_message = "the control plane is granted a database secret it has none of"
  }
}

# Aurora: the control plane is told the cluster as spin's database.external, with no archive or
# handover beside it, and alone reads its password; the cluster takes nothing but TLS from nothing
# but the control plane.
run "an_aurora_cluster_is_the_control_planes_alone" {
  command = plan

  variables {
    database_mode = "aurora"
  }

  override_resource {
    target = aws_security_group.controlplane
    values = { id = "sg-0controlplane" }
  }

  override_resource {
    target = aws_security_group.database
    values = { id = "sg-0database" }
  }

  override_resource {
    target = aws_s3_bucket.documents
    values = { id = "spin-docs-123456789012-us-east-2" }
  }

  assert {
    condition = local.controlplane_document.database == {
      external = {
        endpoint  = "spin-database.cluster-c0spin.us-east-2.rds.amazonaws.com:5432"
        name      = "spin"
        user      = "spin"
        secret_at = "ssm:///aws/reference/secretsmanager/rds!cluster-0spin?region=us-east-2"
        ca_at     = "s3://spin-docs-123456789012-us-east-2/rds-ca.pem?region=us-east-2"
      }
    }
    error_message = "the control plane is not told the cluster as database.external alone"
  }
  assert {
    condition = (
      aws_s3_object.database_ca[0].bucket == "spin-docs-123456789012-us-east-2" &&
      aws_s3_object.database_ca[0].key == "rds-ca.pem" &&
      aws_s3_object.database_ca[0].content == data.http.rds_ca[0].response_body &&
      data.http.rds_ca[0].url == "https://truststore.pki.rds.amazonaws.com/us-east-2/us-east-2-bundle.pem"
    )
    error_message = "the region's RDS CA bundle is not where the control plane's document says"
  }
  assert {
    condition = (
      aws_rds_cluster.database[0].engine == "aurora-postgresql" &&
      aws_rds_cluster.database[0].engine_version == "18" &&
      aws_rds_cluster.database[0].storage_encrypted &&
      aws_rds_cluster.database[0].kms_key_id == "arn:aws:kms:us-east-2:123456789012:key/database" &&
      aws_rds_cluster.database[0].manage_master_user_password &&
      aws_rds_cluster.database[0].master_user_secret_kms_key_id == "arn:aws:kms:us-east-2:123456789012:key/database" &&
      aws_rds_cluster.database[0].serverlessv2_scaling_configuration[0].min_capacity == 0.5 &&
      aws_rds_cluster.database[0].serverlessv2_scaling_configuration[0].max_capacity == 4 &&
      aws_rds_cluster.database[0].deletion_protection && !aws_rds_cluster.database[0].skip_final_snapshot &&
      one([for p in aws_rds_cluster_parameter_group.database[0].parameter : p.value if p.name == "rds.force_ssl"]) == "1"
    )
    error_message = "the cluster is not Aurora PostgreSQL 18 Serverless v2, encrypted under its key with its password RDS's, kept from a destroy, and TLS only"
  }
  assert {
    condition = (
      length(aws_rds_cluster_instance.database) == 2 &&
      toset(aws_rds_cluster_instance.database[*].availability_zone) == toset(["us-east-2a", "us-east-2b"]) &&
      alltrue([for i in aws_rds_cluster_instance.database : i.instance_class == "db.serverless" && !i.publicly_accessible && i.ca_cert_identifier == "rds-ca-ecc384-g1"])
    )
    error_message = "the cluster is not a writer and a reader in two zones, private, under RDS's ECC384 CA"
  }
  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.database_from_controlplane[0].referenced_security_group_id == "sg-0controlplane" &&
      aws_vpc_security_group_ingress_rule.database_from_controlplane[0].from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.database_from_controlplane[0].to_port == 5432 &&
      aws_vpc_security_group_egress_rule.controlplane_to_database[0].referenced_security_group_id == "sg-0database" &&
      aws_rds_cluster.database[0].vpc_security_group_ids == toset(["sg-0database"])
    )
    error_message = "the cluster is reached by something other than the control plane on 5432"
  }
  assert {
    condition = alltrue([for want in [
      ["ItsDatabasesSecret", "arn:aws:ssm:us-east-2:123456789012:parameter/aws/reference/secretsmanager/rds!cluster-0spin"],
      ["ItsDatabasesSecretValue", "arn:aws:secretsmanager:us-east-2:123456789012:secret:rds!cluster-0spin-AbC123"],
      ["ItsDatabasesSecretKey", "arn:aws:kms:us-east-2:123456789012:key/database"],
      ["ItsDatabasesCA", "arn:aws:s3:::spin-docs-123456789012-us-east-2/rds-ca.pem"],
      ] : anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
    s.sid == want[0] && s.resources == toset([want[1]])])])
    error_message = "the control plane is not given its database's password, its key and its CA, or is given more"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.boundary.statement :
      s.sid == "TheDatabasesSecretIsTheControlPlanes" && s.effect == "Deny" &&
      s.resources == toset(["arn:aws:secretsmanager:us-east-2:123456789012:secret:rds!cluster-0spin-AbC123"]) &&
      anytrue([for c in s.condition : c.test == "ArnNotEquals" && toset(c.values) == toset(["arn:aws:iam::123456789012:role/spin-us-east-2-controlplane"])])
      ]) && anytrue([for s in data.aws_iam_policy_document.boundary.statement :
    s.sid == "TheControlPlanesSecrets" && contains(s.resources, "arn:aws:ssm:us-east-2:123456789012:parameter/aws/reference/secretsmanager/rds!cluster-0spin")])
    error_message = "a role other than the control plane's may read the database's password"
  }
  assert {
    condition = output.database == {
      host        = "spin-database.cluster-c0spin.us-east-2.rds.amazonaws.com"
      port        = 5432
      name        = "spin"
      user        = "spin"
      secret_name = "rds!cluster-0spin"
      secret_arn  = "arn:aws:secretsmanager:us-east-2:123456789012:secret:rds!cluster-0spin-AbC123"
      ca          = "s3://spin-docs-123456789012-us-east-2/rds-ca.pem"
    }
    error_message = "the database output does not say the cluster as the control plane reaches it"
  }
}

# An existing cluster: reached at its endpoint, on its port, in the networks it is in alone, with
# its secret's own key.
run "an_existing_cluster_is_reached_where_it_is" {
  command = plan

  variables {
    database_mode                 = "existing"
    existing_database_endpoint    = "db.example.internal:6432"
    existing_database_secret_name = "spin/database"
    existing_database_cidrs       = ["10.50.0.0/16"]
    database_name                 = "spinbox"
  }

  assert {
    condition = (
      length(aws_rds_cluster.database) == 0 &&
      local.controlplane_document.database.external.endpoint == "db.example.internal:6432" &&
      local.controlplane_document.database.external.name == "spinbox" &&
      local.controlplane_document.database.external.secret_at == "ssm:///aws/reference/secretsmanager/spin/database?region=us-east-2" &&
      !contains(keys(local.controlplane_document.database), "archive")
    )
    error_message = "the control plane is not told the existing cluster as database.external alone"
  }
  assert {
    condition = (
      [for r in aws_vpc_security_group_egress_rule.controlplane_to_existing_database : [r.cidr_ipv4, r.from_port, r.to_port]] == [["10.50.0.0/16", 6432, 6432]]
    )
    error_message = "the control plane reaches the existing cluster somewhere other than its port in its networks"
  }
  assert {
    condition = anytrue([for s in data.aws_iam_policy_document.controlplane.statement :
      s.sid == "ItsDatabasesSecretKey" && s.resources == toset(["arn:aws:kms:us-east-2:123456789012:key/existing"]) &&
    anytrue([for c in s.condition : c.variable == "kms:ViaService" && toset(c.values) == toset(["secretsmanager.us-east-2.amazonaws.com"])])])
    error_message = "the control plane cannot decrypt the existing secret through Secrets Manager, or can otherwise"
  }
}

run "an_existing_cluster_names_where_it_is" {
  command = plan

  variables {
    database_mode = "existing"
  }

  expect_failures = [var.existing_database_endpoint, var.existing_database_secret_name, var.existing_database_cidrs]
}

output "name" {
  description = "The installation's name, claimed in its region (claim.tf), which the runners' group and security group are named for."
  value       = local.name
}

output "iam_name" {
  description = "What the installation's IAM names begin with: its name and its region, since IAM is the account's and two regions may each have an installation of one name. The runners' role and instance profile are named for it."
  value       = local.iam_name
}

output "vpc_id" {
  description = "The VPC the runners go in."
  value       = aws_vpc.this.id
}

output "subnet_ids" {
  description = "One public subnet per zone, for the runners' group."
  value       = aws_subnet.public[*].id
}

output "security_group_id" {
  description = "The control plane's group; the runners module opens 8080 on it to its own."
  value       = aws_security_group.controlplane.id
}

output "session_manager_policy_arn" {
  description = "Session Manager into a machine, and nothing else of SSM: what the runners' role is given in place of AmazonSSMManagedInstanceCore, which reads every parameter."
  value       = aws_iam_policy.session_manager.arn
}

output "url" {
  description = "The control plane as runners reach it, the address its certificate names."
  value       = local.url
}

output "ca_cert" {
  description = "The installation's CA certificate, which every component trusts the control plane by."
  value       = tls_self_signed_cert.ca.cert_pem
}

output "runner_document_arn" {
  description = "The runners' document, the one object of the documents' bucket the runners' role reads."
  value       = aws_s3_object.document["runner"].arn
}

output "runner_user_data" {
  description = "A runner's user data: its role and the runners' document, as the systemd credentials Spin OS's spin-boot takes."
  value       = local.user_data["runner"]
}

output "images" {
  description = "The Spin OS images of the installation's release, by role - the control plane's, the runners' and the proxy's: each one's id and root device. The runners module boots the runner's."
  value       = { for role in local.roles : role => { id = local.image[role], root_device = local.root_device[role] } }
}

output "boot_log_group" {
  description = "The CloudWatch log group every machine's boot writes to, a stream per <role>/<step>/<instance-id>: a role's machines are one stream prefix."
  value       = aws_cloudwatch_log_group.boot.name
}

output "runner_boot_log_policy_arn" {
  description = "Writing a runner's boot to that group, under runner/ and nothing else: the runners module attaches it to the runners' role."
  value       = aws_iam_policy.boot_log["runner"].arn
}

output "standard_vcpus" {
  description = "The on-demand standard vCPUs the control plane's and the proxy's machines take at most: two of each while an update replaces one. The runners module counts them against the quota on-demand runners share."
  value       = 2 * (data.aws_ec2_instance_type.controlplane.default_vcpus + data.aws_ec2_instance_type.proxy.default_vcpus)
}

output "name_servers" {
  description = "The domain's public zone's nameservers, which its registrar points at."
  value       = aws_route53_zone.public.name_servers
}

output "domain" {
  description = "The base domain; the runners' relay is tunnel.app.<domain>, dialled at relay_dial."
  value       = var.domain
}

output "public_zone_id" {
  description = "The domain's public zone, where the installation's names are."
  value       = aws_route53_zone.public.zone_id
}

output "identity_key_arn" {
  description = "The KMS key the installation's identity key is sealed under, which only an attested runner opens."
  value       = aws_kms_key.identity.arn
}

output "internal_zone_id" {
  description = "The private zone the components reach each other by, cp.<internal_zone> and proxy.<internal_zone>."
  value       = aws_route53_zone.internal.zone_id
}

output "relay_dial" {
  description = "Where a runner dials the relay, host:port: the proxy inside the VPC, by the name the proxy of the moment points at itself."
  value       = local.runner_document.relay_dial
}

output "collector" {
  description = "Where every process of the installation pushes its telemetry, host:port. Where the collector sends it is set in the dashboard."
  value       = local.collector
}

output "boundary_arn" {
  description = "The permissions boundary every role of the installation carries; the runners module puts it on the runners' role."
  value       = aws_iam_policy.boundary.arn
}

output "disk_key_arn" {
  description = "The KMS key the machines' EBS disks are encrypted under (disks.tf); the runners module names it on the runners' launch template."
  value       = aws_kms_key.disks.arn
}

output "proxy_ip" {
  description = "The proxy's elastic IP, where every name of the installation's domain points: the one address of the installation the internet reaches."
  value       = aws_eip.proxy.public_ip
}

output "proxy_group" {
  description = "The proxy's group of one. Its machine, for `aws ssm start-session --target` (it has no SSH): aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names <this> --query 'AutoScalingGroups[0].Instances[0].InstanceId'."
  value       = aws_autoscaling_group.proxy.name
}

output "bucket" {
  description = "The volumes' bucket: every workspace's disk, versioned under Object Lock, reached only through the VPC's endpoint."
  value       = aws_s3_bucket.volumes.bucket
}

output "database_bucket" {
  description = "The database's archive: the base backups and WAL the control plane ships as it writes, and restores from when its machine is replaced. Its role alone reaches it."
  value       = aws_s3_bucket.database.bucket
}

output "database_handover_bucket" {
  description = "The database's handover records: which control plane machine holds it, and the requests for it. Unversioned, its role alone reaches it."
  value       = aws_s3_bucket.database_handover.bucket
}

output "database" {
  description = "The database its owner runs (database_mode aurora or existing), as the control plane reaches it: the writer's host and port, the database's name, the user it signs in as, the Secrets Manager secret holding that user's password by name and ARN, and the S3 object of the RDS CA bundle its certificate is checked against. Null when the database is the control plane's own (embedded)."
  value = local.external_database ? {
    host        = local.database.host
    port        = local.database.port
    name        = local.database.name
    user        = local.database.user
    secret_name = local.database.secret_name
    secret_arn  = local.database.secret_arn
    ca          = "s3://${local.documents_bucket}/${local.database.ca_key}"
  } : null
}

output "controlplane_group" {
  description = "The control plane's group of one. `aws autoscaling start-instance-refresh --auto-scaling-group-name <this>` replaces its machine beside itself; its machine is reached with `aws ssm start-session`, as the proxy's is."
  value       = aws_autoscaling_group.controlplane.name
}

output "admin_email" {
  description = "Who the first administrator signs in as."
  value       = local.admin_email
}

output "admin_password_parameter" {
  description = "The SSM SecureString holding the first administrator's one-time password: aws ssm get-parameter --with-decryption --name <this>. The first sign-in asks for a new one."
  value       = aws_ssm_parameter.admin_password.name
}

output "region" {
  description = "The region everything here is in, read from the provider rather than asked for."
  value       = local.region
}

output "runner_idle_minutes" {
  description = "How long the fleet is idle before the runners' group is emptied, which is why a first workspace waits for a machine's boot."
  value       = var.runner_idle_minutes
}

output "runners" {
  description = "What this module decides of the runners, for the runners module: the launch template's name, which the control plane makes each host class's group from, its role, which the runners module grants the groups to, what a template's machine needs of an instance type, and what the quota is sized by."
  value = {
    launch_template   = local.runner_template
    controlplane_role = aws_iam_role.controlplane.name
    vcpus_max         = var.runner_vcpus.max
    max_hosts         = var.max_runners
    spot              = var.runner_spot
    data_volume_gb    = var.runner_data_volume_gb
  }
}

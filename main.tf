# A Spinbox installation on AWS: the control plane with its database, proxy and network
# (modules/controlplane), and the runners' group it sizes (modules/runners). What an installation
# usually decides is a variable here; everything else is each module's, used directly where it
# matters - the two are this composed and nothing more.
#
# Every variable here but the three required ones defaults to null, which each module reads as
# its own default: the defaults are said once, where they mean something.

module "controlplane" {
  source = "./modules/controlplane"

  name                = var.name
  spin_version        = var.spin_version
  domain              = var.domain
  acme_email          = var.acme_email
  admin_email         = var.admin_email
  runner_policy       = var.runner_policy
  proxy_allowed_cidrs = var.proxy_allowed_cidrs
  instance_type       = var.instance_type
  proxy_instance_type = var.proxy_instance_type
  collector           = var.collector
  root_volume_gb      = var.controlplane_volume_gb
  image_ids           = var.image_ids
  image_measurements  = var.image_measurements
  installation_config = var.installation_config
  runner_idle_minutes = var.runner_idle_minutes
  decommission        = var.decommission
  runner_groups       = module.runners.runner_groups
  monthly_budget_usd  = var.monthly_budget_usd
  budget_emails       = var.budget_emails
  security_emails     = var.security_emails
  flow_logs           = var.flow_logs
  dns_query_logs      = var.dns_query_logs
  log_retention_days  = var.log_retention_days
  tags                = var.tags
  # The default kind of runner, which the control plane holds its groups to and the dashboard
  # then changes; and what the runners module's launch template needs of an instance type.
  runner_instance_types = var.runner_instance_types
  runner_vcpus          = var.runner_vcpus
  runner_spot           = var.runner_spot
  max_runners           = var.max_runners
  runner_rollout        = var.runner_rollout
  runner_data_volume_gb = var.runner_data_volume_gb
  # The keys the database opens with, which only an operator rotating one changes.
  encryption_key_versions = var.encryption_key_versions
  # The identity keys relying parties trust past the first, which only a rotation changes.
  identity_keys = var.identity_keys
  # Who runs the database: the control plane on its machine, or its owner on Aurora.
  database_mode                 = var.database_mode
  database_name                 = var.database_name
  database_user                 = var.database_user
  database_min_acu              = var.database_min_acu
  database_max_acu              = var.database_max_acu
  existing_database_endpoint    = var.existing_database_endpoint
  existing_database_secret_name = var.existing_database_secret_name
  existing_database_cidrs       = var.existing_database_cidrs
}

module "runners" {
  source = "./modules/runners"

  # Field by field, not the module whole: a reference to the module depends on every output of it,
  # the control plane's group among them, which itself depends on this module's runner_groups. That
  # is a cycle.
  controlplane = {
    name                = module.controlplane.name
    iam_name            = module.controlplane.iam_name
    vpc_id              = module.controlplane.vpc_id
    subnet_ids          = module.controlplane.subnet_ids
    security_group_id   = module.controlplane.security_group_id
    runner_document_arn = module.controlplane.runner_document_arn
    runner_user_data    = module.controlplane.runner_user_data
    images              = module.controlplane.images
    boot_log_policy_arn = module.controlplane.runner_boot_log_policy_arn
    standard_vcpus      = module.controlplane.standard_vcpus
    boundary_arn        = module.controlplane.boundary_arn
    disk_key_arn        = module.controlplane.disk_key_arn
  }
  runners        = module.controlplane.runners
  request_quota  = var.request_quota
  root_volume_gb = var.runner_root_volume_gb
  tags           = var.tags
}

# Not destroyed and remade: its destroy takes away every runner of an installation in use.
moved {
  from = module.controlplane.terraform_data.runner_groups
  to   = module.runners.terraform_data.runner_groups
}

variable "spin_version" {
  description = "The release the installation runs: a release, v<YYYYMMDD>.<N>, or a channel - edge, every release once its images are published and checked on EC2, or stable, one a person promoted. Every machine boots the Spin OS image of the release, as the image catalog has it and its release signed it (the spin provider). A channel is read at every plan, so the release it names moves an installation when its next plan is applied."
  type        = string
}

variable "domain" {
  description = "The base domain: the dashboard is app.<domain>, workspaces are *.ws.<domain>."
  type        = string
}

variable "name" {
  description = "The installation's name, one per region of an account (two regions may share it): every resource's prefix, the SSM path /spin/<name>/, and with the region every IAM name. 2 to 26 characters; modules/controlplane's default is spin."
  type        = string
  default     = null
}

variable "acme_email" {
  description = "The address Let's Encrypt writes to; none is admin@<domain>."
  type        = string
  default     = null
}

variable "admin_email" {
  description = "Who the first administrator signs in as; none is admin@<domain>."
  type        = string
  default     = null
}

variable "runner_policy" {
  description = "The host policy a runner starts with when it joins: shutdown_grace and preemption_source; modules/controlplane's default is a spot runner on AWS with 100s."
  type = object({
    shutdown_grace    = optional(string)
    preemption_source = optional(string)
  })
  default = null
}

variable "proxy_allowed_cidrs" {
  description = "Where users reach the proxy on 443 from; modules/controlplane's default is anywhere."
  type        = list(string)
  default     = null
}

variable "instance_type" {
  description = "The control plane's machine; modules/controlplane's default is t8i.medium."
  type        = string
  default     = null
}

variable "proxy_instance_type" {
  description = "The proxy's machine; modules/controlplane's default is t8i.micro."
  type        = string
  default     = null
}

variable "collector" {
  description = "The collector, as modules/controlplane's collector object: how often metrics are pushed to it; modules/controlplane's default is 60s. Where it sends is set in the dashboard."
  type = object({
    metric_interval = optional(string)
  })
  default = null
}

variable "controlplane_volume_gb" {
  description = "The control plane's disk, which /var - the database and the stores - takes all of past the OS; modules/controlplane's default is 40."
  type        = number
  default     = null
}

variable "image_ids" {
  description = "Spin OS AMIs of your own, one per role - control-plane, runner and proxy - instead of those the catalog names for spin_version in this region."
  type        = map(string)
  default     = null
}

variable "image_measurements" {
  description = "The builds of each role's image - control-plane, runner and proxy - oldest first, each the PCRs an instance of it measures (its manifest's measurements), instead of the catalog's: the control plane's key is answered to the control plane's builds, a host joins only as the runner's, and the proxy is given its token only as the proxy's. The control plane's and the runner's also carry statement and bundle, base64, as spin-os images sign writes them. The last of a role's is the image image_ids names. Required with image_ids."
  type = map(list(object({
    pcr4      = string
    pcr7      = string
    pcr12     = string
    statement = optional(string)
    bundle    = optional(string)
    revoked   = optional(string)
  })))
  default = null
}

variable "installation_config" {
  description = "The installation's config file (spin's configs/spin-example.yaml), as YAML: the control plane seeds its database from it at start, and shows a later change to it in the dashboard to apply or dismiss."
  type        = string
  default     = null
}

variable "runner_idle_minutes" {
  description = "How long the fleet is idle before its runners' group is emptied; modules/controlplane's default is 60."
  type        = number
  default     = null
}

variable "runner_instance_types" {
  description = "The types the runners' group may start, as names or patterns (c8id.*), one CPU generation; see modules/runners."
  type        = list(string)
  default     = null
}

variable "runner_vcpus" {
  description = "How many vCPUs a runner may have, { min, max }; modules/runners' default is 32 to 48."
  type        = object({ min = number, max = number })
  default     = null
}

variable "runner_spot" {
  description = "Every runner a spot instance; modules/runners' default is true."
  type        = bool
  default     = null
}

variable "runner_data_volume_gb" {
  description = "An EBS volume for each runner's data, for instance types with no local NVMe (none of sa-east-1's with nested virtualization have one). modules/runners' default, 0, uses the instance store."
  type        = number
  default     = null
}

variable "runner_root_volume_gb" {
  description = "Each runner's root disk: the OS and the machine's files. modules/runners' default is 30."
  type        = number
  default     = null
}

variable "request_quota" {
  description = "Ask AWS for the vCPU quota max_runners runners need when the account's is lower; modules/runners' default is true."
  type        = bool
  default     = null
}

variable "max_runners" {
  description = "The most runners the group may have; the control plane decides how many it has. modules/controlplane's default is 2."
  type        = number
  default     = null
}

variable "runner_rollout" {
  description = "How a new release reaches the runners: idle, when the fleet next empties, moving no workspace (modules/runners' default); or rolling, replacing them at once, their workspaces suspended and resumed on the new hosts."
  type        = string
  default     = null
}

variable "decommission" {
  description = "Set to true and apply before `tofu destroy`: the buckets lose their VPC-only policies and a destroy empties them, data included (README.md, \"Removing an installation\"). modules/controlplane's default is false."
  type        = bool
  default     = null
}

variable "encryption_key_versions" {
  description = "The versions of the control plane's encryption key: append the next to rotate it, remove the old one only once `controlplane crypto rotate` reports nothing left under it (spin-stack/runbooks key-rotation). modules/controlplane's default is [1]."
  type        = list(number)
  default     = null
}

variable "identity_keys" {
  description = "The identity keys past the installation's first, by the kid `controlplane identity rotate` prints, newest last; a retired one carries the time `controlplane identity retire` prints (spin-stack/runbooks identity-audit-failing). modules/controlplane's default is []."
  type = list(object({
    kid     = string
    retired = optional(string)
  }))
  default = null
}

variable "database_mode" {
  description = "Who runs the installation's database: embedded, the control plane on its machine (modules/controlplane's default); aurora, an Aurora PostgreSQL Serverless v2 cluster the module makes; or existing, a cluster the account already runs (existing_database_*). A change of mode is a new, empty database."
  type        = string
  default     = null
}

variable "database_name" {
  description = "The database the control plane uses on a cluster its owner runs; modules/controlplane's default is spin."
  type        = string
  default     = null
}

variable "database_user" {
  description = "Who the control plane signs in as on a cluster its owner runs - an Aurora cluster's master user, whose password RDS keeps and rotates; modules/controlplane's default is spin."
  type        = string
  default     = null
}

variable "database_min_acu" {
  description = "The least each Aurora instance scales down to, in ACUs; modules/controlplane's default is 0.5."
  type        = number
  default     = null
}

variable "database_max_acu" {
  description = "The most each Aurora instance scales up to, in ACUs; modules/controlplane's default is 4."
  type        = number
  default     = null
}

variable "existing_database_endpoint" {
  description = "With database_mode existing, the writer's host:port."
  type        = string
  default     = null
}

variable "existing_database_secret_name" {
  description = "With database_mode existing, the Secrets Manager secret in this account and region holding database_user's password, as RDS keeps one."
  type        = string
  default     = null
}

variable "existing_database_cidrs" {
  description = "With database_mode existing, the networks the writer is in, which the control plane may reach on its port."
  type        = list(string)
  default     = null
}

variable "monthly_budget_usd" {
  description = "What the installation may cost in a month, in US dollars: an AWS Budget the control plane reads and whose alerts go to budget_emails. Null is no budget."
  type        = number
  default     = null
}

variable "security_emails" {
  description = "Who is emailed when the control plane's role starts a machine itself, and when the control plane is down and again when it is back. Each address confirms two subscriptions once; an unconfirmed one is told nothing."
  type        = list(string)
  default     = null
}

variable "budget_emails" {
  description = "Who is emailed when the month's cost passes 80 % or 100 % of monthly_budget_usd, or is forecast to pass it."
  type        = list(string)
  default     = null
}

variable "flow_logs" {
  description = "Keep the VPC's flow log in CloudWatch: every connection a security group accepted or refused, but no DNS to the VPC's resolver, which it does not see. modules/controlplane's default is true."
  type        = bool
  default     = null
}

variable "dns_query_logs" {
  description = "Keep the VPC resolver's query log in CloudWatch: every name looked up, a workspace's included, and the only record of them: the flow log does not see DNS. modules/controlplane's default is false."
  type        = bool
  default     = null
}

variable "log_retention_days" {
  description = "How long the flow and query logs are kept. modules/controlplane's default is 30."
  type        = number
  default     = null
}

variable "tags" {
  description = "Tags on everything both modules create."
  type        = map(string)
  default     = null
}

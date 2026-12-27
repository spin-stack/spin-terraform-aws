# Every variable with a default is nullable = false: null is "the default", so a module that wraps
# this one - the repository's root - passes what it was given without restating what it means.

variable "name" {
  description = "The installation's name, one per region of an account: every resource's prefix, the SSM path (/spin/<name>/...) each machine's document is at, and - with the region - every IAM name. Two installations of one account may share a name in two regions, and not in one (claim.tf)."
  type        = string
  default     = "spin"
  nullable    = false
  # Twenty-six at most: the longest name made of it is a bucket, "<name>-database-<account>-<region>",
  # and a bucket's is 63 characters with a region of 14 (ap-southeast-4). No dash at either end and
  # none doubled, as a bucket's name may not have them.
  validation {
    condition     = length(var.name) >= 2 && length(var.name) <= 26 && can(regex("^[a-z](-?[a-z0-9])*$", var.name))
    error_message = "name is 2 to 26 lowercase letters, digits and single dashes, starting with a letter and not ending with a dash: it names buckets, IAM roles and an SSM path."
  }
}

variable "spin_version" {
  description = "The release the installation runs: a release, v<YYYYMMDD>.<N>, or a channel - edge, every release once its images are published and checked on EC2, or stable, one a person promoted. Every machine boots the Spin OS image of the release, as the image catalog has it and its release signed it (the spin provider). A channel is read at every plan, so the release it names moves an installation when its next plan is applied."
  type        = string
  validation {
    condition     = can(regex("^(v[0-9]{8}\\.[0-9]+|[a-z][a-z0-9-]*)$", var.spin_version))
    error_message = "spin_version is a dated release, v<YYYYMMDD>.<N>, or a channel: edge, stable."
  }
  # Images of your own carry one release, which the documents name: a channel moves, and would name
  # a release none of them carries.
  validation {
    condition     = length(var.image_ids) == 0 || can(regex("^v[0-9]{8}\\.[0-9]+$", var.spin_version))
    error_message = "With image_ids, spin_version is the release they carry, v<YYYYMMDD>.<N>, not a channel."
  }
}

variable "domain" {
  description = "The base domain: the dashboard is app.<domain>, workspaces are *.ws.<domain>."
  type        = string
}

variable "internal_zone" {
  description = "The private zone the components reach each other by: cp.<this> and proxy.<this>, resolved only inside the VPC."
  type        = string
  default     = "spin.internal"
  nullable    = false
  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.internal_zone))
    error_message = "internal_zone is a DNS name in lower case, e.g. spin.internal."
  }
}

variable "acme_email" {
  description = "The address Let's Encrypt writes to; empty is admin@<domain>."
  type        = string
  default     = ""
  nullable    = false
}

variable "vpc_cidr" {
  description = "The VPC's range, a /16. One /20 public subnet per availability zone is carved from its first half, and one /24 for the proxy per zone from x.x.136.0 on."
  type        = string
  default     = "10.42.0.0/16"
  nullable    = false
  # The subnets are carved at fixed offsets (network.tf, proxy.tf): from a /16 they never overlap
  # and all fit; from anything else they overlap, or fall outside it.
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && endswith(var.vpc_cidr, "/16")
    error_message = "vpc_cidr is an IPv4 /16, e.g. 10.42.0.0/16."
  }
  # A runner drops what its machines send to private ranges (spin's netaddr.NodeNetworks), and
  # only there: a VPC outside them is one its workspaces reach, the control plane's address and
  # the budget it keeps for the runners there among it (spin-stack/spin#3356).
  validation {
    condition = try(anytrue([
      for private in ["10.0.0.0/8", "100.64.0.0/10", "172.16.0.0/12", "192.168.0.0/16", "198.18.0.0/15"] :
      cidrhost("${cidrhost(var.vpc_cidr, 0)}/${split("/", private)[1]}", 0) == cidrhost(private, 0)
    ]), false)
    error_message = "vpc_cidr lies in 10.0.0.0/8, 100.64.0.0/10, 172.16.0.0/12, 192.168.0.0/16 or 198.18.0.0/15, the private ranges a runner keeps its workspaces from."
  }
}

variable "availability_zones" {
  description = "How many zones to make subnets in, at most: a region with fewer gets one in each. The control plane, the proxy and the runners may each be started in any of them, which is what gives a group somewhere to go when a zone runs out - and a zone left out is spot pools a runner is never drawn from. A subnet is its zone's by index, so raising this adds subnets and moves none."
  type        = number
  default     = 8
  nullable    = false
  validation {
    condition     = var.availability_zones >= 2 && var.availability_zones <= 8
    error_message = "availability_zones is 2 to 8: a spot group needs a second zone to go to when one runs out, and the VPC's range has room for eight."
  }
}

variable "instance_type" {
  description = "The control plane's machine: the control plane, its database (PostgreSQL), the collector, and the stores of logs, traces and metrics it runs."
  type        = string
  default     = "t8i.medium"
  nullable    = false
}

variable "root_volume_gb" {
  description = "The control plane's disk: beside the read-only OS, /var takes the rest - the database, the logs' and metrics' stores and their caches. A new size is a new machine, replaced beside the old."
  type        = number
  default     = 40
  nullable    = false
  validation {
    condition     = var.root_volume_gb >= 20
    error_message = "root_volume_gb is at least 20: the OS alone takes some of it."
  }
}

variable "admin_email" {
  description = "Who the first administrator signs in as; empty is admin@<domain>. The control plane makes their one-time password and prints it with `sudo spin-controlplane bootstrap-password` on its machine."
  type        = string
  default     = ""
  nullable    = false
}

variable "flow_logs" {
  description = "Keep the VPC's flow log in CloudWatch: every connection a security group accepted or refused, but no DNS to the VPC's resolver, which it does not see. At a few hosts it is cents a month; a fleet whose workspaces move a lot of data pays about $0.50 a GB of flow records."
  type        = bool
  default     = true
  nullable    = false
}

variable "dns_query_logs" {
  description = "Keep the VPC resolver's query log in CloudWatch: every name looked up, a workspace's included. It is Route 53 Resolver's, and off unless asked for. Each installation that turns it on takes one of the ten CloudWatch Logs resource policies a region of an account may have."
  type        = bool
  default     = false
  nullable    = false
}

variable "log_retention_days" {
  description = "How long the flow and query logs are kept."
  type        = number
  default     = 30
  nullable    = false
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days is one of the retentions CloudWatch has: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, ..."
  }
}

variable "proxy_allowed_cidrs" {
  description = "Where users may reach the proxy on 443 from: the dashboard, workspaces and SSH. Anywhere by default; an office's or a VPN's ranges close the installation to everyone else. The runners reach it from inside the VPC whatever this says, and 80 stays open for the ACME challenge."
  type        = list(string)
  default     = ["0.0.0.0/0"]
  nullable    = false
  validation {
    condition     = length(var.proxy_allowed_cidrs) > 0 && alltrue([for c in var.proxy_allowed_cidrs : can(cidrnetmask(c))])
    error_message = "proxy_allowed_cidrs is at least one IPv4 CIDR."
  }
}

variable "proxy_instance_type" {
  description = "The proxy's machine: Caddy and nothing else, the one address the internet reaches."
  type        = string
  default     = "t8i.micro"
  nullable    = false
}

variable "decommission" {
  description = "Set to true, and applied, before destroying the installation: its buckets lose the policies that refuse every object write from outside the VPC - the destroy runs from outside it - and a destroy empties every bucket, data included, bypassing the GOVERNANCE retention once the legal holds are lifted (README.md, \"Removing an installation\"). Never set on an installation that is to keep its data."
  type        = bool
  default     = false
  nullable    = false
}

variable "object_lock_days" {
  description = "The bucket's default Object Lock retention, in GOVERNANCE mode. A deleted object's bytes last this long, and the bucket's lifecycle (bucket.tf) removes them a day after."
  type        = number
  default     = 30
  nullable    = false
}

variable "encryption_key_versions" {
  description = "The versions of the control plane's encryption key its document names, each a key of its own agreed with the one KMS key (attested_key.tf): the highest seals, every one listed opens what was sealed under it. A rotation appends the next version and applies - the control plane is replaced onto it - then runs `controlplane crypto rotate`; a version is removed only once that reports nothing left under it and the database archive keeps no base backup from before (spin-stack/runbooks key-rotation). A version removed while anything is sealed under it is that data lost."
  type        = list(number)
  default     = [1]
  nullable    = false
  validation {
    condition = (
      length(var.encryption_key_versions) > 0 &&
      alltrue([for v in var.encryption_key_versions : v >= 1 && floor(v) == v]) &&
      length(distinct(var.encryption_key_versions)) == length(var.encryption_key_versions)
    )
    error_message = "encryption_key_versions names at least one version, each a whole number from 1, none twice."
  }
}

variable "identity_keys" {
  description = "The identity keys workspaces' tokens and certificates are signed with past the installation's first, each by the kid `controlplane identity rotate` prints, newest last: the newest not retired signs, and every one listed is published at id.<domain> and verifies what it signed until its retired time (RFC 3339), which `controlplane identity retire` prints. The first key is listed only to retire it. A key the control plane made that is not listed here is never published, accepted or signed with (spin-stack/runbooks identity-audit-failing)."
  type = list(object({
    kid     = string
    retired = optional(string)
  }))
  default  = []
  nullable = false
  validation {
    condition = (
      alltrue([for k in var.identity_keys : k.kid != "" && (k.retired == null || can(timeadd(k.retired, "0s")))]) &&
      length(distinct([for k in var.identity_keys : k.kid])) == length(var.identity_keys)
    )
    error_message = "identity_keys names each kid once, none empty, and a retired time is RFC 3339."
  }
}

variable "database_lock_days" {
  description = "The database archive's default Object Lock retention, in GOVERNANCE mode: how long what a delete or an overwrite left there can still be restored. The lifecycle removes it a day after (database_bucket.tf). Every base backup and WAL segment the archive prunes is held this long, so the archive's size is this many days of it on top of what it keeps: a week is the window to notice a wrong delete."
  type        = number
  default     = 7
  nullable    = false
  validation {
    condition     = var.database_lock_days >= 1
    error_message = "database_lock_days is at least one."
  }
}

variable "runner_policy" {
  description = "The host policy a runner starts with when it joins: how long it stays up once told to stop - a little less than the two minutes a spot reclaim gives - and the cloud that announces a reclaim."
  type = object({
    shutdown_grace    = optional(string, "100s")
    preemption_source = optional(string, "aws")
  })
  default  = {}
  nullable = false
  validation {
    condition     = can(regex("^[0-9]+s$", var.runner_policy.shutdown_grace)) && contains(["aws", "gcp", "azure"], var.runner_policy.preemption_source)
    error_message = "runner_policy.shutdown_grace is whole seconds, e.g. 100s, and preemption_source is aws, gcp or azure."
  }
}

variable "installation_config" {
  description = <<-EOT
    The installation's config file (spin's configs/spin-example.yaml), as YAML. This module adds
    what it knows - the domain, who joins as a host, the autoscaling settings below - and writes
    it where the control plane reads it at every start, which seeds the database from it before
    it serves. What the file later says differently is shown in the dashboard to apply or
    dismiss, and nothing is written over what an administrator decided.
  EOT
  type        = string
  default     = ""
  nullable    = false
}

variable "runner_idle_minutes" {
  description = "How long the fleet has no workspace running, starting or waiting before the runners' group is emptied."
  type        = number
  default     = 60
  nullable    = false
  validation {
    condition     = var.runner_idle_minutes >= 1
    error_message = "runner_idle_minutes is at least one."
  }
}

variable "tags" {
  description = "Tags on everything this module creates."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "image_publisher" {
  description = "The AWS account that publishes Spin OS's images (spin-stack/ami): an image the catalog names is one it owns, or it is not booted."
  type        = string
  default     = "277203350136"
  nullable    = false
  validation {
    condition     = can(regex("^[0-9]{12}$", var.image_publisher))
    error_message = "image_publisher is an AWS account id, twelve digits."
  }
}

variable "image_ids" {
  description = "Spin OS AMIs of your own, one per role - control-plane, runner and proxy - instead of those the catalog names for spin_version in this region. Each must carry that release, laid for that role: a machine refuses a document of another release, and an image laid for another role."
  type        = map(string)
  default     = {}
  nullable    = false
  validation {
    condition = length(var.image_ids) == 0 || (
      toset(keys(var.image_ids)) == toset(["control-plane", "runner", "proxy"]) &&
      alltrue([for id in values(var.image_ids) : can(regex("^ami-[0-9a-f]{17}$", id))])
    )
    error_message = "image_ids names an AMI for each of control-plane, runner and proxy, or none."
  }
}

variable "monthly_budget_usd" {
  description = "What the installation may cost in a month, in US dollars: an AWS Budget on its spin:installation tag (budget.tf), which the control plane reads and alerts reach. Null is no budget."
  type        = number
  default     = null
  validation {
    condition     = var.monthly_budget_usd == null ? true : var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd is an amount above zero, or null for none."
  }
}

variable "security_emails" {
  description = "Who AWS emails when the control plane's role starts a machine itself (alarms.tf), and when the control plane is down and again when it is back (uptime.tf). Each address confirms each of the two topics once, and an unconfirmed one is told nothing."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "budget_emails" {
  description = "Who AWS emails when the month's cost passes 80 % or 100 % of monthly_budget_usd, or is forecast to pass it."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "image_measurements" {
  description = "The builds of each role's image - control-plane, runner and proxy - oldest first, each the PCRs an instance of it measures (its manifest's measurements, SHA384 in lowercase hex), instead of the catalog's: the control plane's key is answered to the control plane's builds (attested_key.tf), a host joins only as the runner's, and the proxy is given its token only as the proxy's (host_attestation). The control plane's and the runner's also carry statement and bundle, base64, as spin-os images sign writes them: what their images' publisher signed of those PCRs. The last of a role's is the image image_ids names. Required with image_ids."
  type = map(list(object({
    pcr4      = string
    pcr7      = string
    pcr12     = string
    statement = optional(string)
    bundle    = optional(string)
    # Why the build is not to be run: no machine of it
    # is trusted, and a release whose newest build is revoked is not installed (attested_key.tf).
    revoked = optional(string)
  })))
  default = null
  validation {
    condition = var.image_measurements == null ? true : (
      toset(keys(var.image_measurements)) == toset(["control-plane", "runner", "proxy"]) &&
      alltrue([for builds in values(var.image_measurements) : length(builds) > 0 && alltrue([for b in builds : alltrue([for pcr in [b.pcr4, b.pcr7, b.pcr12] : can(regex("^[0-9a-f]{96}$", pcr))])])]) &&
      alltrue([for role in ["control-plane", "runner"] : alltrue([for b in var.image_measurements[role] : can(base64decode(b.statement)) && can(base64decode(b.bundle))])])
    )
    error_message = "image_measurements are the control-plane's, the runner's and the proxy's builds, at least one each, each three SHA384 digests: 96 lowercase hex digits, as NitroTPM reports them; the control plane's and the runner's with their statement and bundle, base64."
  }
}

# The runners: the default host class the control plane holds the runners' groups to (spin's
# internal/controlplane/domain/hostclass), which this seeds and the dashboard then changes, and what
# the launch template the runners module makes needs of an instance type.

variable "runner_instance_types" {
  description = <<-EOT
    The types the group may start, as EC2's allowed_instance_types takes them: names, or patterns
    with * (c8id.*). The group starts any type they match that has vcpus and the disk data_volume_gb
    leaves the data on - a local NVMe while it is 0, so a d variant - and AWS adds the sizes and
    types it brings out without this list changing.

    Keep them one CPU generation: a checkpoint records the processor and its flags as -cpu host
    showed them (MachineIdentity in spin's internal/runner/vmm), and resumes only onto a host that
    shows the same - a workspace suspended at night on one family and brought back on another
    cold-boots. Nested virtualization is offered on C8i, M8i, R8i (and their d variants), C7i, M7i,
    R7i and I7i. Not c8i* for c8i.*: that matches the flex types too.

    For spot, the more pools a request can draw on the likelier a machine, and one type is one
    pool per zone. How the types these match score in a region, before installing:
      aws ec2 get-spot-placement-scores --target-capacity 1 --region-names <region> \
        --single-availability-zone --instance-requirements-with-metadata \
        '{"ArchitectureTypes":["x86_64"],"InstanceRequirements":{"VCpuCount":{"Min":32,"Max":48},"MemoryMiB":{"Min":65536},"LocalStorage":"required","AllowedInstanceTypes":[<the types>]}}'
  EOT
  type        = list(string)
  default     = ["c8i.*", "c8id.*", "m8i.*", "m8id.*", "r8i.*", "r8id.*"]
  nullable    = false
  validation {
    condition     = length(var.runner_instance_types) > 0
    error_message = "runner_instance_types names at least one."
  }
}

variable "runner_vcpus" {
  description = "How many vCPUs a runner may have, at least and at most: each type instance_types matches within it is a pool the group may draw on. max is also what the quota is sized by (quota.tf)."
  type        = object({ min = number, max = number })
  default     = { min = 32, max = 48 }
  nullable    = false
  validation {
    condition     = var.runner_vcpus.min >= 2 && var.runner_vcpus.min <= var.runner_vcpus.max
    error_message = "runner_vcpus is min <= max, min at least 2."
  }
}

variable "runner_spot" {
  description = "Every host a spot instance. The policy a runner joins under (the control plane module's runner_policy) is what tells each one a stop is a reclaim."
  type        = bool
  default     = true
  nullable    = false
}

variable "max_runners" {
  description = "The most runners the group may have. How many it has is the control plane's to decide: none until a workspace waits for a host, and none again once nothing has run for the control plane module's runner_idle_minutes. A runner full at the most waits every workspace after it until one stops; each one more is runner_vcpus' maximum more in the quota request_quota asks for."
  type        = number
  default     = 2
  nullable    = false
  validation {
    condition     = var.max_runners >= 1
    error_message = "max_runners is at least one; a group that may have none is one no workspace can wait for."
  }
}

variable "runner_rollout" {
  description = "How a new release reaches the runners. idle: when the fleet next empties - no workspace running, starting or being saved - the next host boots it, and no workspace is moved for it; until then a host of the old release keeps the workspaces it runs and takes no new one, and what it still runs drain_within_hours (24, an installation setting) after the update is suspended. rolling: the hosts are replaced at once, one at a time, each old one's workspaces suspended to the bucket and resumed on the new one - for a fleet that never empties. Either waits until a first runner of the new release has joined, where that release is one after v20261227.02."
  type        = string
  default     = "idle"
  nullable    = false
  validation {
    condition     = contains(["idle", "rolling"], var.runner_rollout)
    error_message = "runner_rollout is idle or rolling."
  }
}

variable "runner_drain_seconds" {
  description = "How long a host the group is taking away is held while it empties itself: the termination hook's timeout. At least the pool token's --shutdown-grace; the hook is left to expire, so this is also how long each scale-in takes."
  type        = number
  default     = 150
  nullable    = false
  validation {
    condition     = var.runner_drain_seconds >= 30 && var.runner_drain_seconds <= 7200
    error_message = "runner_drain_seconds is between 30 and 7200, the hook's own bounds."
  }
}

variable "runner_groups" {
  description = "The runners module's runner_groups output, what takes the runners' groups away on a destroy: the control plane's group depends on it, so it goes first and makes none of them again."
  type        = string
  default     = ""
  nullable    = false
}

variable "runner_data_volume_gb" {
  description = "An EBS volume for the runner's data, for an instance type with no local NVMe. Zero uses the instance store, which is the right disk for volumes' cache and costs nothing more. A machine's boot takes an empty EBS volume where it has one, and the instance store otherwise."
  type        = number
  default     = 0
  nullable    = false
}


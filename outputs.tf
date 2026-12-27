# What an operator has after an apply, and what they do with it. An installation nobody can sign
# in to is an installation that is not up, so the way in comes first and comes with its own
# commands: /login offers the identity providers there are, and a new installation has none.
locals {
  aws = "aws --region ${module.controlplane.region}"
  # The default kind of runner's group, as the control plane names the one it makes.
  default_runners = "${module.controlplane.name}-runners-default"

  sign_in = {
    url  = "https://app.${var.domain}"
    user = module.controlplane.admin_email
    # Read from the control plane's database, the one copy there is, over a session rather than
    # SendCommand: a command's output stays in SSM's history for anyone with
    # ssm:GetCommandInvocation, a session's goes only to the terminal that opened it.
    password = "${format(local.session, module.controlplane.controlplane_group)} --document-name AWS-StartInteractiveCommand --parameters command='sudo spin-controlplane bootstrap-password'"
  }

  # Whether a group's machine is in service, and if it is not, what the group last did and why.
  status = "${local.aws} autoscaling describe-auto-scaling-groups --auto-scaling-group-names %s --query 'AutoScalingGroups[0].Instances[].[InstanceId,LifecycleState]' --output text"
  why    = "${local.aws} autoscaling describe-scaling-activities --auto-scaling-group-name %s --max-items 3 --query 'Activities[].[StatusCode,StatusMessage]' --output text"
  # A machine is reached through Session Manager - no port 22 and no key - and the one to reach is
  # the one in service, not whichever the group lists first.
  session = "${local.aws} ssm start-session --target $(${local.aws} autoscaling describe-auto-scaling-groups --auto-scaling-group-names %s --query \"AutoScalingGroups[0].Instances[?LifecycleState=='InService'] | [0].InstanceId\" --output text)"
  # What each machine's boot said, kept after the machine is gone: a role's machines are a stream
  # prefix (spin's boot names a stream <role>/<step>/<instance>), so one role is read without an
  # instance to look up, and --follow keeps reading as the next one boots.
  boot_log_of = "${local.aws} logs tail ${module.controlplane.boot_log_group} --log-stream-name-prefix %s/ --since 1h --follow"
  boot_log = {
    for role in ["control-plane", "proxy", "runner"] : role => format(local.boot_log_of, role)
  }

  next_steps = join("\n", concat(
    [
      "1. DNS: ${var.domain}'s zone is this installation's, in Route 53. Where the domain is",
      "   registered - or in its parent's zone, for a subdomain - set its nameservers to:",
      "     ${join(" ", module.controlplane.name_servers)}",
      "   When this answers ${module.controlplane.proxy_ip}, they are there:",
      "     dig +short app.${var.domain}",
      "   The proxy gets its certificate a few minutes after that.",
      "",
      "2. Wait for the installation to come up: about ten minutes the first time. Each machine",
      "   says InService when it is ready:",
      "     ${format(local.status, module.controlplane.controlplane_group)}",
      "     ${format(local.status, module.controlplane.proxy_group)}",
      "   If one is not, what went wrong is in its boot's log, and in what its group last did:",
      "     ${local.boot_log["control-plane"]}",
      "     ${local.boot_log["proxy"]}",
      "     ${format(local.why, module.controlplane.controlplane_group)}",
      "",
      "3. Sign in at ${local.sign_in.url} as ${local.sign_in.user}, with the one-time password the",
      "   control plane made at its first start. This prints it, through Session Manager (the AWS",
      "   CLI's session-manager-plugin); until that start it says the control plane has not started:",
      "     ${local.sign_in.password}",
      "   The first page asks you for a password of your own.",
      "",
      "4. The runners start at zero: the first workspace you create starts one, which takes a few",
      "   minutes, and a runner is given back after ${module.controlplane.runner_idle_minutes} idle minutes unless its kind keeps room free.",
      "   The control plane makes a group per kind of runner (Admin -> Runners), the default's first:",
      "     ${format(local.status, local.default_runners)}",
      "",
      "5. A shell on a machine, when you need one:",
      "     ${format(local.session, module.controlplane.controlplane_group)}",
    ],
    [
      "",
      "6. The installation keeps its own logs, traces and metrics on the control plane's machine,",
      "   over the logs bucket. Its dashboards are under Observe -> Metrics, for administrators;",
      "   what is kept is Admin -> Settings -> Telemetry.",
    ],
  ))
}

# Read as prose: `tofu output -raw next_steps`.
output "next_steps" {
  description = "What to do now that the apply is done, in order: DNS, the first sign-in, what the runners do, and how to reach a machine. Read it with `tofu output -raw next_steps`."
  value       = local.next_steps
  # Nothing in it is a secret. Marked so that no plan prints it - a destroy's listed it as an
  # output going away, forty lines of what to do next under a plan that removes everything - and
  # it is read when it is wanted, with -raw, which prints it as it is.
  sensitive = true
}

output "dashboard" {
  description = "The installation's dashboard."
  value       = "https://app.${var.domain}"
}

output "first_sign_in" {
  description = "The setup page, the first administrator, and the command that prints their one-time password from the control plane's machine, through Session Manager (session-manager-plugin): the control plane makes it at its first start and keeps it until it is replaced."
  value       = local.sign_in
}

output "name_servers" {
  description = "The domain's zone's nameservers: what its registrar, or its parent's zone, points at."
  value       = module.controlplane.name_servers
}

output "proxy_ip" {
  description = "The proxy's elastic IP, where every name of the installation's domain points: the one address of the installation the internet reaches."
  value       = module.controlplane.proxy_ip
}

output "controlplane_group" {
  description = "The control plane's group of one; its machine is reached with `aws ssm start-session --target <instance>`."
  value       = module.controlplane.controlplane_group
}

output "update_status" {
  description = "After an apply that changed a machine: how its replacement went. Successful, InProgress, or RollbackSuccessful with the reason - after which the old machine serves again, at once or, for a control plane that had handed its database over, once its watch has started it on the copy it kept."
  value = {
    for g in [module.controlplane.controlplane_group, module.controlplane.proxy_group] :
    g => "${local.aws} autoscaling describe-instance-refreshes --auto-scaling-group-name ${g} --max-records 1 --query 'InstanceRefreshes[0].[Status,StatusReason,PercentageComplete]' --output text"
  }
}

# The group keeps its old launch template until a refresh succeeds, so a machine launched from any
# other is the refresh's. It waits on the launch hook until its heartbeat times out; abandoning it
# ends that wait now, and the rollback, asked for first, keeps the refresh from launching another.
output "update_abort" {
  description = "After an apply whose new machine will not come up: the command that stops waiting for it - rolls the refresh back and abandons the launch the hook still holds - so the next apply can change the group. One command per group."
  value = {
    for g in [module.controlplane.controlplane_group, module.controlplane.proxy_group] :
    g => join(" ", [
      "v=$(${local.aws} autoscaling describe-auto-scaling-groups --auto-scaling-group-names ${g} --query 'AutoScalingGroups[0].LaunchTemplate.Version' --output text);",
      "${local.aws} autoscaling rollback-instance-refresh --auto-scaling-group-name ${g};",
      "for i in $(${local.aws} autoscaling describe-auto-scaling-groups --auto-scaling-group-names ${g} --query \"AutoScalingGroups[0].Instances[?LifecycleState=='Pending:Wait' && LaunchTemplate.Version!='$v'].InstanceId\" --output text);",
      "do ${local.aws} autoscaling complete-lifecycle-action --auto-scaling-group-name ${g} --lifecycle-hook-name ready --lifecycle-action-result ABANDON --instance-id $i; done",
    ])
  }
}

output "boot_log" {
  description = "By role, the command that reads what its machines' boots said - the ones that are gone included - and follows the next one's."
  value       = local.boot_log
}

output "runners_group" {
  description = "The default kind of runner's group, which the control plane makes and sizes: empty until a workspace waits for one. Each other kind's is <name>-runners-<kind>."
  value       = local.default_runners
}

output "database" {
  description = "The database its owner runs, as the control plane reaches it - host, port, name, user, the secret holding the password by name and ARN, and the RDS CA bundle's S3 object - or null when the database is the control plane's own."
  value       = module.controlplane.database
}

output "controlplane" {
  description = "Everything modules/controlplane outputs."
  value       = module.controlplane
}

output "runners" {
  description = "Everything modules/runners outputs."
  value       = module.runners
}

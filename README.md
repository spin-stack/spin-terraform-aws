# Spinbox on AWS

A [Spinbox](https://github.com/spin-stack/spin) installation on AWS, as one module:

![An installation: the proxy, the control plane and the runners in one VPC, and what is kept beside it](docs/diagrams/installation.svg)

```hcl
module "spin" {
  source       = "github.com/spin-stack/spin-terraform-aws?ref=<release>"
  spin_version = "v20261019.02"
  domain       = "example.com"
}
```

`<release>` is one of this module's releases, `v<YYYYMMDD>.<NN>` tags: the newest is the first
on [its releases](https://github.com/spin-stack/spin-terraform-aws/releases)
(`gh release list -R spin-stack/spin-terraform-aws`). `spin_version` is a spin release,
`v<YYYYMMDD>.<N>`, or a channel: `edge`, every release once its images are published and checked on
EC2, or `stable`, a release a person promoted.

Every machine boots **Spin OS** of that release, one image per role - the control plane's, the
runners' and the proxy's, each laid with that role's part of the release and signed by that role's
Secure Boot key: the images [spin-stack/ami](https://github.com/spin-stack/ami) builds and
publishes. Where each is, role by role and region by region, is the image catalog on this
repository's [`catalog` branch](https://github.com/spin-stack/spin-terraform-aws/tree/catalog),
which the ami repository's release, revoke and promote workflows write. The module reads it through
the `spin` provider ([spin-stack/terraform-provider-spin](https://github.com/spin-stack/terraform-provider-spin)),
which believes a release's images and the PCRs its machines prove only as the release's workflow
signed them, whoever wrote the branch: a release, or a channel, with none in the installation's
region, or none it signed, is refused at plan. `image_ids` names images of your own build instead,
one per role.

The root composes two modules, and each can be used on its own
(`github.com/spin-stack/spin-terraform-aws//modules/controlplane?ref=<release>`) where the root does
not expose what an installation needs to decide:

- **`modules/controlplane`** - the VPC, the buckets, the database's archive, the control plane's
  machine, the proxy's on its own, the installation's CA and secrets, and the document each
  machine starts on.
- **`modules/runners`** - an autoscaling group of runners that join by themselves, spot by
  default, that the control plane sizes: none until a workspace waits for a host, and none again
  once nothing has run for `runner_idle_minutes`, unless its host class keeps room free. It takes
  the control plane module's outputs whole, its name among them.

A variable of the root left unset is the module's own default: each defaults to null, which
the modules read as their default, so a default is said once. `examples/complete` is an
installation, `examples/minimal` the least one is (a release and a domain), and each module's
inputs and outputs are in its own README. `task lint` validates both examples, lints with
TFLint, scans with Trivy - each finding this installation decides against is ignored at its resource, with
the reason - checks those READMEs against the code (`task docs` writes them), and runs each
module's tests against its plan. `task` is go-tools': install it once with
`go install github.com/spin-stack/go-tools/cmd/task@latest`.

## Before you start

- [OpenTofu](https://opentofu.org/docs/intro/install/) 1.11 or newer, the
  [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) signed
  in to the account (`aws sts get-caller-identity` answers), and the
  [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
  for a shell on the control plane's or the proxy's machine. A runner has none: its serial console,
  its boot log and its metrics say what it does.
- A domain, or a subdomain of one, that is the installation's alone: its zone is made here, in
  Route 53 ($0.50 a month), and whoever registered it points its nameservers at the
  `name_servers` output.
- Room for runners. Each is a spot machine of 32 to 48 vCPUs with a local NVMe, of any type and
  size `runner_instance_types` matches (C8i, M8i and R8i by default: one generation, and their d
  variants while the data is on the instance store), in any zone of the region, and a new
  account's spot vCPU quota may be lower than one of them; `request_quota` asks AWS for what
  `max_runners` of them take, 96 vCPUs with the defaults
  (Service Quotas → EC2 → "All Standard Spot Instance Requests"). The quota is the account's: a
  CI fleet in the same account and region draws on it too. How likely spot is to give and keep
  one in the region you chose, per zone, from 1 to 10 - below 7, widen `runner_vcpus`, give the
  runners an EBS data volume (`runner_data_volume_gb`, which lets the types without a local NVMe
  in too) or use on-demand (`runner_spot = false`):

  ```bash
  aws ec2 get-spot-placement-scores --target-capacity 1 --region-names <region> \
    --single-availability-zone --instance-requirements-with-metadata \
    '{"ArchitectureTypes":["x86_64"],"InstanceRequirements":{"VCpuCount":{"Min":32,"Max":48},"MemoryMiB":{"Min":65536},"LocalStorage":"required","AllowedInstanceTypes":["c8id.*","m8id.*","r8id.*"]}}'
  ```
- To know that you are the licensee of the third-party software your installation downloads.
  Once an administrator accepts its terms in the setup wizard or in Admin → Extensions, the
  installation downloads that software from its makers, into your own account and for your
  organization's own use: the VS Code server (Microsoft) and the agent CLIs (Claude Code, Codex,
  T3 Code). Spinbox does not distribute or sell any of it.

## Installing

Once per account and region, a bucket and a KMS key for OpenTofu's state (the state holds the
installation's CA key, so it is encrypted and never a file on your machine), and EBS encryption
by default in the region, so no disk made there is in the clear (`bootstrap/disks.tf`):

```bash
cd bootstrap
tofu init && tofu apply
```

Then the installation. `examples/complete` is one; copy it anywhere, or use it as it is:

```bash
cd ../examples/complete
cp terraform.tfvars.example terraform.tfvars    # and fill it in
$(tofu -chdir=../../bootstrap output -raw init)
tofu apply
tofu output -raw next_steps
```

`next_steps` says the rest, in order: the DNS records, how to tell the installation is up (about
ten minutes the first time) and where to look if it is not, and the first sign-in - `admin@<domain>`
(`admin_email`) with the one-time password the control plane made at its first start, printed on
its machine through Session Manager.

## Updating

<!-- BEGIN website:aws/update - spin-stack/website's refgen includes what is between these
markers, verbatim, as its page on updating: this section is that page's one source. -->
An installation on a channel (`spin_version = "edge"` or `"stable"`) is updated by its next plan:
the channel names the newer release, and the plan shows its images and the key policies its builds
change. One on a release changes `spin_version` in `terraform.tfvars` to the new one. Either way:

```bash
tofu plan     # the image, the launch templates and the documents change, and nothing else
tofu apply
```

The module has releases of its own, `v<YYYYMMDD>.<NN>` tags: an installation that pins one
(`?ref=v<YYYYMMDD>.<NN>`) gets the module's changes when you move the ref, not when main moves. The
spin release it runs is `spin_version`'s, and moves without the module's ref. The newest is the first
on [its releases](https://github.com/spin-stack/spin-terraform-aws/releases).

The control plane and the proxy are each replaced beside themselves. The old proxy serves until the
new one does. The control plane's database has one writer, so the old control plane serves until
the new one asks for it, then archives what it wrote and stops: the installation has no control
plane until the new one has restored the database and started - seconds, which `spin` waits out
for a read and a workspace does not notice, unless the release changes (below). How it went is
`tofu output update_status`: `InProgress`, `Successful`, or `RollbackSuccessful` with the reason.

A new control plane that fails before it lets anybody in loses nothing, where both releases are ones
after v20261227.01: the old machine keeps its own copy of the database, and its watch starts its
control plane on that copy within a minute or two of the new one giving up - or takes the name back
after fifteen minutes when the new machine died without a word. Once the new one has let somebody
in, the installation is the new machine's: nothing goes back by itself, and what fails is repaired
there. A machine of an earlier release throws its copy away as it hands the database over, so an
update from it that fails after that can need the database restored by hand.

`tofu output boot_log` - one command per role, since a role's machines are one stream prefix - says
why the new one did not come up. Until the launch hook gives up on a new machine that never comes
up, the refresh holds the group and an apply that changes it is refused; `tofu output update_abort`,
by group, is the command that rolls it back now.

A new machine that fails has its group roll the update back at once, where its release is one after
v20261227.01. One of an earlier release does not ask, and the group starts the new release again and
again for up to an hour before it goes back by itself: each time, a control plane takes the database
from the one that serves.

An apply writes each role's document over the last. After an update that was rolled back the newest
is the new release's, and a machine of the release before that starts then - one its group replaces,
or a runner more - reads the last document written for its own release, which the bucket keeps for 30
days. The control plane starts its runners from its own release's launch template version in the same
way. Both need the release that runs to be one after v20261227.02. An earlier one refuses the new
release's document, and its group can replace no machine until `spin_version` is the old release's
again and applied.

What is applied while `spin_version` is still the new release's goes into that release's documents
alone: an identity key retired, a build no longer trusted or a CA replaced reaches no machine that
runs the release before until `spin_version` names that one again and is applied. With `image_ids` the
launch template does not say its machines' release, so the control plane starts its runners from the
last version applied, which after such an update is the new release's.

A change to anything else a machine starts on -
`installation_config`, the autoscaling settings, the control plane's or the proxy's instance
type - rolls out the same way. A change to a machine's document alone reaches it when it next starts; to start one now:

```bash
aws autoscaling start-instance-refresh --auto-scaling-group-name <group>
```

A runner cannot take a release in place either - its root is read-only and verified - and how it
gets one is `runner_rollout`. `idle`, the default, replaces no host while it runs a workspace: the
control plane empties the group once nothing runs, starts or is still being saved to the bucket, and
the next host it starts boots the new release. What a host of the old release runs when the control
plane is replaced goes on running there, reached as before. The host takes no new workspace, and the
autoscaler replaces its machine once nothing is left on it. A workspace suspended there next starts
on a host of the new release, from its disk: its memory is of the old release and is not kept. The
installation setting `drain_within_hours` (24 by default) after the update, what still runs on the
host is suspended.

A release after v20261227.02 does none of that until a runner of it has joined. An image that does not
come up then ends nothing that runs. The control plane asks for one runner at a time as a try, and
waits longer after each that does not join. In a group at its most hosts one old host makes place for
the try: one that holds nothing, or the one that holds least. No second one is emptied for it. With one
host, its workspaces are suspended to their disks and start again once a runner joins. Admin -> Overview
says so when two tries in a row did not.

That needs both ends of the update to be of a release that does it. The control plane reads the
builds of the hosts still running from this module, which finds them by their `spin:release` tag:

- The new release is one after v20261224.04. An earlier control plane refuses every host of another
  release.
- The host runs v20261223.01 or later. A new control plane refuses one of a release before that.
- The host's machine was started by a version of this module that tags it. One started before has no
  tag, so the first update after moving to this version suspends its workspaces within thirty
  minutes, and they start again on a host of the new release from their disks. To avoid that, move
  the module first, with the same `spin_version`, and update once each runner has been replaced.

A host refused by a newer release for ten minutes, with no registration accepted between, stops the
workspaces it runs, saving their disks to the bucket. The control plane revokes it thirty minutes
after it starts, and moves each workspace to a host of the new release the installation setting
`rehome_after_seconds` (300 by default) later. So a workspace on such a host is down for roughly 20
to 25 minutes of an update, and its memory is not kept. With `rehome_after_seconds` 0, or when the
workspace left more on the host than `rehome_max_unpublished_bytes` (0 by default) allows, it waits
for a person. An update that hands the name back within the ten minutes stops nothing.

`rolling` is for a fleet that never empties: the hosts are replaced at once, one at a time with
the new one first, each old one leaving by its drain - its workspaces suspended to the bucket and
resumed on another host. A release after v20261227.02 begins once a first new runner has joined.

A release older than the one that last started the database refuses to start on it: going back
past a change to the schema is a restore of the database from its archive to a point before it,
not an update.
<!-- END website:aws/update -->

### How spin-stack releases the module and rolls it out

A person cuts the module's releases from main (`gh workflow run release.yml --ref main`, which names
the next one today). main is what spin-stack's own installation, spinbox.dev, runs first.

For the installations spin-stack runs, the edit to `spin_version` or the module's ref is a pull
request nobody writes, and every step of it is a workflow run, with its log: spin-stack/ship-it,
which coordinates them, dispatches spin-stack/ami's release workflow for each spin release, which
builds and publishes its image, checks it on EC2, puts it in the catalog and moves `edge` to it; and
it dispatches spin-terraform-aws's `.github/workflows/propose.yml` for each deployment its
`ship-it.yaml` names - on main for one that follows main, on the newest release's tag for one that
follows the releases - which opens, or rewrites, the pull request there that moves the module's ref.
A person merges that, and applies.

## Operating it

What drain, activate and revoke do to a runner, and how to undo each, is spin's
`docs/runners.md`. What is AWS's is replacing a runner's machine - after a revoke, or when one is
wedged: terminate its instance in the group without lowering the group's size, and the group starts
another, which joins by its role as a new host.

```bash
aws autoscaling describe-auto-scaling-instances \
  --query 'AutoScalingInstances[?starts_with(AutoScalingGroupName, `<name>-runners-`)].[InstanceId,LifecycleState,HealthStatus]' --output table
aws autoscaling terminate-instance-in-auto-scaling-group --instance-id <i-...> --no-should-decrement-desired-capacity
```

Drain it first if it still runs workspaces you want kept. With nothing waiting for a host the
control plane may have sized the group to zero already, and then there is nothing to replace: the
next workspace that waits starts one.

## Several installations in one account

An account holds as many installations as it has names and regions for: two of different names in
one region, and two of one name in two regions. `name` is what tells them apart within a region -
every regional name is under it: the buckets (`<name>-volumes-<account>-<region>`), the groups,
the security groups, and the parameters and log groups under `/spin/<name>/`. IAM is the account's
and not a region's, so what it names carries the region too (`<name>-<region>-controlplane`), and so
does the audience a runner signs its join for.

One name in one region is one installation. The name is claimed before anything is made under it
(`/spin/<name>/claim`): a second installation of that name in that region stops at the claim, with
nothing of it made. A name is 2 to 26 characters, which keeps the longest bucket name within S3's
63.

What the account has once, the installations share: the Spin OS image of a release (read, never
changed, by each), and the EC2 vCPU quota of a region, which each installation's `request_quota`
checks against its own runners alone - where several share a region, leave it to one of them.

## Removing an installation

<!-- BEGIN website:aws/remove - spin-stack/website's refgen includes what is between these
markers, verbatim, as its page on removing an installation: this section is that page's one
source. -->
An installation keeps its data past a plain `tofu destroy`: the volumes, the database's archive
and the logs are in buckets a destroy does not empty, and every bucket refuses object writes and
deletes from outside the VPC - the root account's included, so they cannot be emptied from a
laptop either. Removing one is said first, applied, and only then destroyed:

1. Set `decommission = true` on the module and apply. Nothing but the buckets changes: their
   VPC-only policies go, and each is marked to be emptied by a destroy - every version, the
   GOVERNANCE retention bypassed. An Aurora cluster of the module's (`database_mode = "aurora"`)
   loses its deletion protection too, and is destroyed without a final snapshot.

   ```bash
   tofu apply   # with decommission = true in module "spin"
   ```

2. Lift every legal hold, all of them in the volumes' bucket. spin holds what each image is rebuilt
   from, and the provider's destroy (hashicorp/aws 6.66) lifts a hold and then deletes that version
   without the bypass, which the retention refuses: the destroy stops on that bucket.

   ```bash
   b=$(tofu show -json | jq -r 'first(.. | objects | select(.mode? == "managed" and .type? == "aws_s3_bucket" and .name? == "volumes")) | .values.bucket')
   aws s3api list-object-versions --bucket $b --output json | jq -r '(.Versions // [])[] | [.Key, .VersionId] | @tsv' |
     while IFS=$'\t' read -r key id; do aws s3api put-object-legal-hold --bucket $b --key "$key" --version-id "$id" --legal-hold Status=OFF; done
   ```

3. The KMS keys - the encryption key's, the volumes' and the identity's - and the CA refuse to be
   destroyed, because an apply that replaced one would leave an installation nothing can open.
   Note the keys, take them out of the state, destroy, and schedule each key's deletion (the
   destroy takes their aliases):

   ```bash
   keys=$(tofu show -json | jq -r '.. | objects | select(.mode? == "managed" and .type? == "aws_kms_key") | .values.key_id')
   tofu state rm $(tofu state list | grep -E '\.aws_kms_key\.|\.tls_(private_key|self_signed_cert)\.ca$')
   tofu destroy
   for id in $keys; do aws kms schedule-key-deletion --key-id $id --pending-window-in-days 7; done
   ```

The apply has to come first: a destroy empties a bucket as its state says, so `decommission`
set only on the destroy changes nothing - it stops with `BucketNotEmpty`. A destroy that already
stopped takes the same apply, limited to the buckets and policies the state still has: a bucket
named that the destroy already removed would be made again. Its plan is those buckets'
`force_destroy` turned on and their policies removed, and nothing else; then step 2 again:

```bash
tofu apply $(tofu state list | grep -E '\.aws_s3_bucket(_policy)?\.[^.]+$' | sed 's/^/-target=/')
# step 2's loop
tofu destroy
```

What is left are the keys, scheduled for deletion in seven days. The state bucket and its key
(`bootstrap/`) are every installation's in the account and region, and are removed apart, after
the last of them.
<!-- END website:aws/remove -->

`.github/workflows/fresh-install.yml` runs all of it every week - bootstrap, an installation, its
first sign-in and this removal - in an account of its own, and says what that account needs.

## What it decides, and why

- **A machine is its release's image, and is told its role and where its document is.** Every
  machine boots Spin OS of `spin_version`: a read-only root the kernel checks every block of, into
  which spin laid what its `release.yml` signed, checked against the signature when the image was
  built. A machine fetches nothing. Its user data is two systemd credentials - its role and the
  S3 object its document is - which systemd-imds imports and nothing runs. Everything else -
  where the database's archive is, the name it takes, the collector - is in that document, and every step is
  `spin-boot`'s, in Go with tests (spin's `internal/installation/boot`); a document naming another
  release than the image's is refused. Nothing is a container: each role is a binary under systemd,
  as its own user.
- **This apply writes every document and parameter, and no machine writes one.** The documents,
  the installation's configuration, the CA, the encryption key and the first administrator's
  password are all this module's; the permissions boundary denies every role of the
  installation `ssm:PutParameter` and all but a read of the documents' bucket. A machine that was
  taken cannot leave a value for the next one to start on. The documents are objects, not
  parameters: the control plane's carries what each image's release signed of it, past the 8 KB
  a parameter holds.
- **The encryption key and the first password never reach the state.** The password is an
  ephemeral value written through a write-only attribute, once (`value_wo_version`). The key is
  written nowhere: the control plane agrees it with a KMS key at every start, only on a machine
  that proves its image (`attested_key.tf`). That KMS key is, with the database, the
  installation, so nothing here replaces it; the key is rotated by appending a version to
  `encryption_key_versions` (each a key of its own from the same KMS key) and running spin's
  `controlplane crypto rotate`. The CA is in the state on purpose - its certificate is in the proxy's and the runners'
  documents - so **encrypt the state** (OpenTofu's `encryption` block; a KMS key is the simplest).
- **Runners join by who they are.** A runner signs a GetCallerIdentity with its instance role,
  bound to this installation and to its host id, and the control plane asks STS whose signature
  it is (spin's `internal/domain/hostjoin`). The installation's configuration names the runners'
  role and the policy its machines start under (`runner_policy`: a spot reclaim announced by
  AWS and 100 seconds to empty itself). There is no token to mint, rotate or publish, and the
  runners' role reads its own document and nothing else.
- **A runner runs its image's release**, and nothing else: its machine fetches nothing and hands
  over to no other `spin-boot`. Whether the control plane serves a runner of that release is the
  control plane's to say when the runner registers (spin's `internal/controlplane/compat`). One of
  an earlier release keeps the workspaces it runs and takes no new one until it is empty; one of a
  later release, or of one too old, is refused. So after an update is abandoned, the old control
  plane goes on serving the runners of its release. A runner of another release is a runner of
  another image.
- **No NAT gateway, no interface endpoints.** Every machine has a public address in a public
  subnet, and the bucket is reached through the S3 gateway endpoint, which is free. A NAT is
  $32 a month and a charge per GB before a workspace runs; an interface endpoint is $7 a
  month per zone each. A public address is not an open door: each machine's security group is
  what the internet may reach of it, and for all but one of them that is nothing.
- **The proxy is the only machine the internet reaches**, on 80 and 443, TCP alone,
  and it holds nothing but its own certificates and the CA certificate it trusts the control
  plane by. The control
  plane has no rule for the internet at all - its public address is a way out - and its 8080
  answers the proxy and the runners alone; the proxy may reach the control plane on 8080 and the
  web on 80 and 443, and nothing else. A runner has no ingress. None of them has SSH: Session
  Manager is the way in, and IMDSv2 is required everywhere.
- **Inside the VPC the components are names.** A private zone, `internal_zone`
  (`spin.internal`, $0.50 a month), holds `cp.` and `proxy.` with a ten-second TTL, each
  written by the machine it names: the control plane's certificate carries `cp.spin.internal`,
  and the proxy, the runners and the collector's clients dial it, so a machine replaced is a
  record changed rather than an address in every runner's configuration. The runners reach the
  relay at `proxy.spin.internal` too, checking its certificate as `tunnel.app.<domain>`, so the
  relay never leaves the VPC and the proxy's 443 need not be open to wherever runners happen to
  be: `proxy_allowed_cidrs` can be the users' networks alone (80 stays open for the ACME
  challenge). The domain's public zone is the installation's too, and `app.`, `tunnel.app.` and
  `*.ws.` in it point at the proxy's elastic IP: the workspaces under a name of their own, so
  none is a subdomain of the dashboard's.
- **An update is a machine beside the old one, not a stop.** The control plane and the proxy
  are each an autoscaling group of one, and a change to what a machine is - `spin_version`, the
  image, the size - is a new launch template the group's instance refresh rolls out at 100%
  healthy: the new machine starts before the old one is retired, and a launch hook holds the
  refresh until it says it serves, abandoning it - and keeping the old - if it never does. While a
  control plane or a proxy of the release before still runs, its builds stay trusted beside the
  new ones (`attested_key.tf`): the old control plane opens the database until the new one leads,
  and goes on doing so if it never does. The first apply after it is gone drops them. A new
  control plane points `cp.` at itself and starts, which takes the term: the old one,
  superseded, closes and stays down, and runners and the proxy reconnect within seconds while
  every workspace runs on. A new control plane that fails before it is in service hands the
  installation back: its control plane stopped, `cp.` pointed where it was, the launch
  abandoned. Each control plane machine then runs `spin-boot watch`, which keeps its control
  plane to whose the name is - serving it when the name is its own, which is how the old one
  takes the term back; taking the name back when the machine it points at has answered nothing
  for fifteen minutes; asking to be replaced when it cannot serve for ten. A new proxy puts back
  the certificates the last one had from their own bucket (versioned, no Object Lock), starts
  Caddy, and once Caddy answers points `proxy.` at itself and takes the elastic IP; its watch
  saves what Caddy issues every five minutes, following no link out of Caddy's directory. What
  is lost is seconds of API and open connections, never a workspace. Each image is its role's
  Spin OS of the release, the id the catalog names and the publishing account owns, so it moves
  with `spin_version` - the release it names, or the one its channel names - or `image_ids`: an
  image published again for a release reaches an installation at its next plan, which shows it. A change to a
  document alone reaches a machine when it next starts: `aws autoscaling
  start-instance-refresh` on its group.
- **The proxy has subnets of its own**, and the control plane takes a browser's address only
  from them (`trusted_proxies`, declared in the installation's configuration): a runner,
  elsewhere in the VPC, cannot pass as the proxy.
- **No role can make itself more.** Every role both modules create carries one permissions
  boundary: none may write IAM or pass a role, assume any role but the runner scope, touch the
  VPC's network or a security group, write a parameter or a document, run commands on another machine through
  SSM, or lift the bucket's lock or the logs; and none but the control plane's reaches the
  database's archive. A policy attached later, by mistake or from a
  machine that was taken, cannot grant past it.
- **The control plane's secrets are its role's alone.** Session Manager is given as a policy of
  this module's - the agent's registration and its channels - and not AWS's
  `AmazonSSMManagedInstanceCore`, which also reads every parameter in the account: the
  parameters are under the account's `aws/ssm` key, so on the proxy it opened the encryption key.
  A runner has no Session Manager at all: its image carries no agent and its role is given none.
  The boundary backs this: no role but the control plane's reads the key, the CA's key, the first
  password or the installation's configuration.
- **What crossed the network is kept.** The VPC's flow log goes to CloudWatch for
  `log_retention_days` (30); `flow_logs = false` turns it off. The resolver's query log is
  Route 53 Resolver's, and `dns_query_logs = true` asks for it.
- **Telemetry, kept by the installation itself.** Grafana Alloy on the control plane's machine is
  the one collector, pinned by `collector` (the package and its SHA-256): the control plane, the
  proxy and every runner push OTLP to it on 4317, which only they may reach. It keeps what it is
  given in the stores beside it, on the same machine and on loopback only: logs and traces in
  Quickwit and metrics in VictoriaMetrics, both over the logs bucket - Quickwit's indexes and
  metastore, and the metric store's backups under `metrics/`, taken every quarter of an hour and
  as the machine stops, so a machine a release replaces takes nothing with it. Nothing leaves the
  installation, and there is no backend's token to hold. Grafana over the metric store is served
  to administrators alone, inside the dashboard (Observe → Metrics), signed in by a token the
  control plane signs. Each store is a systemd unit of its own user, started only while the
  control plane beside it leads. Which traces and metrics are kept is the dashboard's (Admin →
  Settings → Telemetry): every trace that failed anywhere, every one slower than a threshold, a
  percent of the rest, and the metrics dropped by name; Alloy reads it every thirty seconds and
  decides at the end of each trace. The same page shows what the collector kept and failed to
  over its last minute. Metrics are pushed every 60 seconds, a point a minute per series.
- **Each promise is a test.** `tofu test` in each module plans it with no account and asserts
  the above - the user data, the documents, the secrets, the ingress rules, IMDSv2, encryption,
  the bucket's lock and policy, the roles and their boundary - and `task lint` runs it with the
  format check and validation, in CI on every push.
- **The bucket answers object requests only through that endpoint.** A runner's credential is
  minted by the control plane for an hour and scoped to its volumes; copied off the machine,
  it opens nothing. Bucket-level calls stay open to the account, so this module can still be
  applied from outside the VPC.
- **The control plane's role cannot lift the lock.** It may not bypass a retention, rewrite
  the bucket's policy or change its Object Lock rule. Spinbox writes the bucket's lifecycle rules
  itself, so this module declares none.
- **The control plane sizes the group, not a schedule or a metric.** It is the one that knows a
  workspace is waiting for a host, and that the last one stopped an hour ago. The first create
  or start of the day waits in *Waiting for a host* for the few minutes a runner takes to boot
  and install; the control plane has asked the group for one, and places the workspace on it
  when it registers. It asks at once for every host the waiting workspaces need, up to
  `max_runners` (2 by default): at the most, a workspace waits until one on a full runner stops,
  so the number trades that wait against the quota it asks for, and costs nothing while the
  runners are back to none. Two also leaves room for another while a runner that AWS warns it may
  take back holds work. It gives a host back when it is spare: one holding nothing that only it has,
  idle for `runner_idle_minutes`, is cordoned and that instance removed, so the control plane and
  not the group chooses which. With
  every host spare, that is back to none - unless the host class keeps room free (its buffer,
  Admin -> Runners). The default class this module seeds keeps none.
- **The control plane makes the groups, one per kind of runner.** A host class (Admin ->
  Runners) is what its group's machines are - instance types, vCPUs, spot or on-demand, how many
  at most - and the control plane makes the group `<name>-runners-<class>` from the runners
  module's launch template and holds it to the class; this module seeds the default class from
  its `runner_*` variables. What a machine boots is the template's alone: the control plane's role
  may start that template and pass the runners' role, and nothing else (the runners module's
  `controlplane_fleet`, and the boundary's `iam:PassRole` statements). A release moves the
  template's default version, which each group takes - at once when `runner_rollout` is
  `rolling`. None of the groups is in this state, so `tofu destroy` takes them away itself
  (`modules/runners/groups.tf`), with the AWS CLI it already asks for.
- **The installation's configuration is this module's.** `installation_config` is the
  installation's config file (spin's `configs/spin-example.yaml`); this module adds the domain,
  who joins as a host and the autoscaling settings, and writes it where the control plane reads
  it at every start. It is then the file's one author.
- **A scale-in is a drain.** The group's termination hook holds a host for `drain_seconds`; the
  runner reads the lifecycle state from the metadata service and suspends its workspaces to
  the bucket, where they resume on the next host. A spot reclaim is the same with a two-minute
  notice. The warning that may come before it starts no replacement: the runner takes no more
  work, and its machine goes back once nothing keeps it.
- **The database is the control plane's, on its machine, and outlives it through its archive.**
  By default no managed database: PostgreSQL runs beside the control plane from binaries the release
  carries, and nothing else opens it, so there is no port of it in any security group and no
  password of it anywhere. Every release replaces that machine and its disk, so the control plane
  ships a base backup and every WAL segment as it is written to a bucket of its own,
  `<name>-database-<account>-<region>` (the `database_bucket` output), sealed under the
  installation's key before it leaves the machine; the machine that replaces it restores from
  there before it serves. The bucket is versioned under a GOVERNANCE Object Lock of seven
  days (`database_lock_days`), as spin requires of every store it opens, and what a delete or an overwrite left goes a
  day after the lock lets it. Only the control plane's role reaches it - list, read, write and
  delete, read its versioning and its lock, and no version - and the boundary refuses it to every other role and refuses every role the erasing of
  a version. It is never the volumes' bucket, whose credentials hosts hold, and where it is is in
  the control plane's document, since the database cannot say where its own backup is. Which
  machine holds the database, beating every fifteen seconds, and a machine asking for it are in a
  bucket of their own, `<name>-database-handover-<account>-<region>` (the
  `database_handover_bucket` output): unversioned and unlocked, since in the archive's every beat
  was a version kept, and reached by the control plane's role alone.
- **Or the database is its owner's.** `database_mode = "aurora"` makes an Aurora PostgreSQL 18
  Serverless v2 cluster instead (`modules/controlplane/database.tf`): a writer and a reader in two
  zones, between `database_min_acu` and `database_max_acu`, its storage and its master user's
  secret under a KMS key of its own, `rds.force_ssl` on, and 5432 open to the control plane's
  security group alone. RDS makes the master user's password, keeps it in Secrets Manager and
  rotates it; it never reaches the state. `database_mode = "existing"` uses a cluster the account
  already runs: `existing_database_endpoint`, `existing_database_secret_name`, and
  `existing_database_cidrs`, the networks the control plane may reach it in, through a peering
  or transit gateway you add. Either way the control plane's document says `database.external`
  and no archive or handover: the control plane reads the password through
  `/aws/reference/secretsmanager/<secret>` for every connection, so a rotation needs no restart,
  and checks the server's certificate against the region's RDS CA bundle, which each plan fetches
  and the apply writes beside the documents. The boundary refuses that secret to every other
  role. Backups and failover are the cluster's (seven days of them on this module's own). A change
  of mode is a new, empty database: nothing copies one into the other. The archive's buckets stay,
  so an installation moved off its own database keeps what it was. The `database` output gives
  the endpoint, the user, the secret and the CA bundle's object.
- **Small machines.** The proxy is `t8i.micro` and the control plane `t8i.medium` by default:
  the control plane's machine holds the control plane, its database, Alloy and the stores of logs,
  traces and metrics it runs. With no runner up, the installation still pays for those two
  machines and their disks, their public IPv4 addresses, the KMS keys, the Route 53 zone and
  health check, the buckets and the CloudWatch logs: $2.34 for the one day an installation was
  measured left up (spin-stack/ci's `budget.tf`), some $70 a month.

Hosts outside the group are still added the ordinary way - a one-time token from Admin → Hosts
and `spin-install runner` - and are policed by the same control plane.

#!/usr/bin/env bash
# The fresh install's steps (.github/workflows/fresh-install.yml), one a call: `task
# fresh-install -- <step>`. In bash, and in a file shellcheck reads, as they were in the workflow:
# the Taskfile's own shell has no umask, and a script there is one no linter reads. What a step
# hands the next - a variable, a directory on PATH, an output - goes where GitHub reads it, or to
# stdout outside a run. The removal is fresh-install-remove.sh's, which the run calls at both ends.
#
# Each step runs as GitHub ran it: errexit, and pipefail and nounset where the step asked them.
# TF_VAR_spin_version and TF_VAR_domain are the run's, from the steps release and domain.
#
# The upgrade (UPGRADE=true) installs the release before the newest with the module as it was when
# that release was published (previous), and the steps that make and use that installation are
# that commit's own until upgrade moves it to this commit and the newest release: what an operator
# who updates does. FRESH_INSTALL_BEFORE is that commit's checkout while they are.
# shellcheck disable=SC2154
set -e
cd "$(dirname "$0")/.."

if [ -n "${FRESH_INSTALL_BEFORE:-}" ]; then
  case "${1:-}" in
    bootstrap | installation | delegate | wait-machines | sign-in | smoke | why)
      # Unset, or a commit that has this redirect too - the newest tag may be this commit - runs
      # itself again, forever.
      before=${FRESH_INSTALL_BEFORE}
      unset FRESH_INSTALL_BEFORE
      exec bash "${before}/hack/fresh-install.sh" "$@"
      ;;
  esac
fi

# Every release the image catalog can install in the region, oldest first: every role's newest build
# registered here. The catalog is its branch, as the module's provider reads it; whether a release
# is what its workflow signed is the provider's to say when it is installed, not this choice's.
installable() {
  local f
  # The release, when each role's newest build - the highest r<N> - has an image in the region.
  # shellcheck disable=SC2016 # jq's variables, not the shell's
  local newest_here='select([("control-plane", "runner", "proxy") as $n
    | try (.roles[$n].builds | to_entries | max_by(.key | ltrimstr("r") | tonumber) | .value.images[$r]) catch null]
    | all(. != null)) | .release'
  git fetch -q origin catalog
  for f in $(git ls-tree --name-only FETCH_HEAD releases/); do
    git show "FETCH_HEAD:${f}" | jq -r --arg r "${AWS_REGION}" "${newest_here}"
  done | sort
}

# What a module from before the catalog could install: its images.json and measurements.json.
installable_before_catalog() {
  jq -r --arg r "${AWS_REGION}" --slurpfile m measurements.json '[to_entries[] | .key as $v | .value as $img
    | select(all("control-plane", "runner", "proxy"; $img[.][$r] and ($m[0][$v][.] // {} | length > 0))) | $v] | sort | .[]' images.json
}

# The newest release the catalog can install in the region. None is a failure: main installs
# nothing. spin-stack/ami's release publishes in the regions its release.yml names, which must
# include this one.
release() {
  set -euo pipefail
  local release
  release=$(installable | tail -n 1)
  if [ -z "${release}" ]; then
    echo "::error::the image catalog has no release with every role's image in ${AWS_REGION}: a release must be published in ${AWS_REGION} by spin-stack/ami (release.yml)"
    exit 1
  fi
  echo "TF_VAR_spin_version=${release}" >> "${GITHUB_ENV:-/dev/stdout}"
}

# The upgrade's starting point, after release: what an installation that follows this module's
# releases runs now - its newest tag - and the newest release that module installs here, before
# the newest. Not the commit before main's: main may by then need a release newer than the one it
# starts from (c085ee7 took from the hosts what v20261106.01 still read). A tag from before the
# catalog reads its own images.json, and installs only what that names.
previous() {
  set -euo pipefail
  local to=${TF_VAR_spin_version} from tag
  tag=$(git tag --list 'v*' --sort=-version:refname | head -n 1)
  if [ -z "${tag}" ]; then
    echo "::error::this module has no release to upgrade from: the checkout has no tags (fetch-depth: 0)"
    exit 1
  fi
  git worktree add --detach "${RUNNER_TEMP}/before" "${tag}"
  if [ -f "${RUNNER_TEMP}/before/images.json" ]; then
    from=$(cd "${RUNNER_TEMP}/before" && installable_before_catalog | grep -Fxv "${to}" | tail -n 1)
  else
    from=$(installable | grep -Fx -B 1 "${to}" | grep -Fvx "${to}" || true)
  fi
  if [ -z "${from}" ]; then
    echo "::error::the module at ${tag} has no release before ${to} that installs in ${AWS_REGION}: there is nothing to upgrade from"
    exit 1
  fi
  echo "upgrading from ${from} (module at ${tag}) to ${to}"
  {
    echo "TF_VAR_spin_version=${from}"
    echo "UPGRADE_TO=${to}"
    echo "FRESH_INSTALL_BEFORE=${RUNNER_TEMP}/before"
  } >> "${GITHUB_ENV:-/dev/stdout}"
}

# The CLI of the release installed, from its public package, checked as docs/releases.md in spin
# checks a file: signed by release.yml at main, and its provenance naming this release by the
# file's SHA-384, the one digest its subject names.
cli() {
  set -euo pipefail
  local identity=https://github.com/spin-stack/spin/.github/workflows/release.yml@refs/heads/main
  local issuer=https://token.actions.githubusercontent.com
  local dir="${RUNNER_TEMP}/cli" built usage
  oras pull --no-tty -o "${dir}" "ghcr.io/spin-stack/spin-release:${TF_VAR_spin_version}-spin-linux-amd64"
  cosign verify-blob --bundle "${dir}/spin-linux-amd64.sigstore.json" --certificate-identity "${identity}" \
    --certificate-oidc-issuer "${issuer}" "${dir}/spin-linux-amd64"
  cosign verify-blob-attestation --type slsaprovenance1 --bundle "${dir}/spin-linux-amd64.provenance.sigstore.json" \
    --digest "$(sha384sum "${dir}/spin-linux-amd64" | cut -d' ' -f1)" --digestAlg sha384 \
    --certificate-identity "${identity}" --certificate-oidc-issuer "${issuer}"
  built=$(jq -r .dsseEnvelope.payload "${dir}/spin-linux-amd64.provenance.sigstore.json" | base64 -d |
    jq -r .predicate.buildDefinition.externalParameters.version)
  if [ "${built}" != "${TF_VAR_spin_version}" ]; then
    echo "::error::spin-linux-amd64 of ${TF_VAR_spin_version} says it was built as ${built}"
    exit 1
  fi
  mkdir -p "${RUNNER_TEMP}/bin"
  install -m 755 "${dir}/spin-linux-amd64" "${RUNNER_TEMP}/bin/spin"
  echo "${RUNNER_TEMP}/bin" >> "${GITHUB_PATH:-/dev/stdout}"
  # Only while the newest release installed predates `spin smoke` (v20261015.01 did,
  # when this was written): an older CLI's `smoke --help` is its root's help, exit 0. Once one
  # that has it is merged, a CLI without it is a failure and this goes.
  usage=$("${RUNNER_TEMP}/bin/spin" smoke --help)
  if grep -q '^  spin smoke ' <<< "${usage}"; then
    echo "smoke=true" >> "${GITHUB_OUTPUT:-/dev/stdout}"
  else
    echo "::warning::spin ${TF_VAR_spin_version} has no 'spin smoke': the installation is signed in to and not used"
  fi
}

# What each run of the last five weeks cost, by its spin:run tag, into the job's summary. Cost
# Explorer answers a day late, and only by a tag the account activated (fresh-install.yml says
# how); what carries no tag - data transfer, some API calls - is in no run's line.
cost() {
  set -euo pipefail
  local runs
  aws ce get-cost-and-usage --time-period "Start=$(date -u -d '-35 days' +%F),End=$(date -u +%F)" \
    --granularity MONTHLY --metrics UnblendedCost \
    --filter '{"Tags": {"Key": "spin:purpose", "Values": ["fresh-install"]}}' \
    --group-by Type=TAG,Key=spin:run > "${RUNNER_TEMP}/cost.json"
  # A month is a period of its own, so a run is summed across the two a window may cross.
  runs=$(jq -r --arg repo "${GITHUB_REPOSITORY:-spin-stack/spin-terraform-aws}" '
    [.ResultsByTime[].Groups[] | {run: (.Keys[0] | sub("^spin:run\\$"; "")), usd: (.Metrics.UnblendedCost.Amount | tonumber)}]
    | group_by(.run) | map({run: .[0].run, usd: (map(.usd) | add)}) | sort_by(.run) | .[]
    | "| \(if .run == "" then "no spin:run" else "[\(.run)](https://github.com/\($repo)/actions/runs/\(.run))" end) | \(.usd * 100 | round / 100) |"' \
    "${RUNNER_TEMP}/cost.json")
  {
    echo "### What the fresh installs cost"
    echo
    if [ -z "${runs}" ]; then
      echo "Nothing in the bill by spin:purpose=fresh-install: the tags are not active yet, or no tagged run is a day old."
    else
      echo "| Run | USD |"
      echo "|---|---|"
      echo "${runs}"
    fi
  } >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
}

domain() {
  set -euo pipefail
  local zone
  zone=$(aws route53 get-hosted-zone --id "${ZONE_ID}" --query HostedZone.Name --output text)
  # A held installation's address and its administrator's email reach the walk only in the
  # encrypted sign-in (walk), so the plans and outputs that print the domain print it masked.
  if [ "${HOLD_MINUTES:-0}" != 0 ]; then
    echo "::add-mask::r${GITHUB_RUN_NUMBER}.qa.${zone%.}"
  fi
  echo "TF_VAR_domain=r${GITHUB_RUN_NUMBER}.qa.${zone%.}" >> "${GITHUB_ENV:-/dev/stdout}"
}

bootstrap() {
  cd bootstrap
  tofu init -lockfile=readonly
  tofu apply -auto-approve
}

installation() {
  cd examples/complete
  local init
  # Read first, so that an output that fails stops the step rather than running what is left.
  init=$(tofu -chdir=../../bootstrap output -raw init)
  # Bootstrap's output is the whole init command, its backend's arguments included: split as words.
  ${init} -lockfile=readonly
  tofu apply -auto-approve
}

delegate() {
  set -euo pipefail
  cd examples/complete
  jq -n --arg d "${TF_VAR_domain}" --argjson ns "$(tofu output -json name_servers)" \
    '{Changes: [{Action: "UPSERT", ResourceRecordSet: {Name: $d, Type: "NS", TTL: 60, ResourceRecords: [$ns[] | {Value: .}]}}]}' \
    > "${RUNNER_TEMP}/delegation.json"
  aws route53 change-resource-record-sets --hosted-zone-id "${ZONE_ID}" --change-batch "file://${RUNNER_TEMP}/delegation.json"
}

undelegate() {
  jq '.Changes[0].Action = "DELETE"' "${RUNNER_TEMP}/delegation.json" > "${RUNNER_TEMP}/undelegation.json"
  aws route53 change-resource-record-sets --hosted-zone-id "${ZONE_ID}" --change-batch "file://${RUNNER_TEMP}/undelegation.json"
}

wait-machines() {
  set -euo pipefail
  cd examples/complete
  local group
  for group in $(tofu output -json update_status | jq -r 'keys[]'); do
    until aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "${group}" \
      --query "AutoScalingGroups[0].Instances[?LifecycleState=='InService']" --output text | grep -q .; do
      sleep 30
    done
    echo "${group} is in service"
  done
}

# The first sign-in, as the installation's administrator: its session token in
# ${RUNNER_TEMP}/session-token, for the smoke: a session is the person, every procedure an API
# key's scopes would name included. The address, the email and the password left current are in
# ${RUNNER_TEMP}/walk.json, for a held run's walk to sign in with.
sign-in() {
  set -euo pipefail
  cd examples/complete
  umask 077
  local sign_in password endpoint token force fresh
  sign_in=$(tofu output -json first_sign_in)
  # Session Manager's own lines come around what the command prints, and a control plane that has
  # not started yet prints why instead: the password is the line of rand.Text's 26 characters.
  until password=$(eval "$(jq -r .password <<< "${sign_in}")" < /dev/null | tr -d '\r' | grep -xE '[A-Z2-7]{26}'); do
    sleep 30
  done
  echo "::add-mask::${password}"
  jq -n --arg e "$(jq -r .user <<< "${sign_in}")" --arg p "${password}" '{email: $e, password: $p}' > "${RUNNER_TEMP}/login.json"
  endpoint=$(jq -r .url <<< "${sign_in}")
  until curl -fsS -o "${RUNNER_TEMP}/session.json" -H 'Content-Type: application/json' --data-binary "@${RUNNER_TEMP}/login.json" \
    "${endpoint}/spin.v1.SetupService/PasswordLogin"; do
    sleep 30
  done
  token=$(jq -r '.sessionToken // empty' "${RUNNER_TEMP}/session.json")
  [ -n "${token}" ]
  echo "::add-mask::${token}"
  printf '%s' "${token}" > "${RUNNER_TEMP}/session-token"
  echo "SPIN_ENDPOINT=${endpoint}" >> "${GITHUB_ENV:-/dev/stdout}"
  force=$(jq -r '.forcePasswordChange // false' "${RUNNER_TEMP}/session.json")
  echo "signed in; force_password_change: ${force}"
  # A session opened with the one-time password may only change it (whileChangingThePassword in
  # spin), so it is changed, to one nobody needs again: the session stays, the others go. An
  # upper, a lower and a digit, as the control plane's strength check asks.
  if [ "${force}" = true ]; then
    fresh="Aa1$(openssl rand -hex 24)"
    echo "::add-mask::${fresh}"
    jq -n --arg c "${password}" --arg n "${fresh}" '{currentPassword: $c, newPassword: $n}' > "${RUNNER_TEMP}/change.json"
    printf 'Authorization: Bearer %s\n' "${token}" > "${RUNNER_TEMP}/bearer"
    curl -fsS -o /dev/null -H 'Content-Type: application/json' -H "@${RUNNER_TEMP}/bearer" \
      --data-binary "@${RUNNER_TEMP}/change.json" "${endpoint}/spin.v1.SetupService/ChangePassword"
    rm "${RUNNER_TEMP}/change.json" "${RUNNER_TEMP}/bearer"
  fi
  jq -n --arg u "${endpoint}" --arg e "$(jq -r .email "${RUNNER_TEMP}/login.json")" --arg p "${fresh:-${password}}" \
    '{url: $u, email: $e, password: $p}' > "${RUNNER_TEMP}/walk.json"
  rm "${RUNNER_TEMP}/login.json" "${RUNNER_TEMP}/session.json"
}

# The walk's sign-in encrypted to WALK_AGE_RECIPIENT, and to WALKER_AGE_RECIPIENT when the run was
# given one (the walker's own, made for the walk), which the run uploads as an artifact
# (fresh-install.yml): the repository is public, so it leaves the run no other way. The plaintext
# goes once the encrypted copy is there.
#
# Its password is a new one-time one, made for the walk on the control plane's machine as an
# administrator locked out makes theirs, with the smoke's passkey cleared: only the login such a
# password opens may register an administrator's first passkey, which the walk's browser then does
# (spin-stack/spin#4766). It opens none after an hour. A session prints it, as in sign-in, since a
# command's output stays in SSM's history.
walk() {
  set -euo pipefail
  umask 077
  local sign_in said password
  sign_in=$(tofu -chdir=examples/complete output -json first_sign_in)
  said=$(eval "$(jq -r '.user as $u | .password | sub("bootstrap-password"; "bootstrap-password --for \($u) --clear-passkeys")' <<< "${sign_in}")" \
    < /dev/null 2>&1 | tr -d '\r') || true
  if password=$(grep -xE '[A-Z2-7]{26}' <<< "${said}"); then
    echo "::add-mask::${password}"
    jq --arg p "${password}" '.password = $p' "${RUNNER_TEMP}/walk.json" > "${RUNNER_TEMP}/walk-now.json"
    mv "${RUNNER_TEMP}/walk-now.json" "${RUNNER_TEMP}/walk.json"
  elif grep -qF 'unknown flag: --for' <<< "${said}"; then
    # Only while the newest release installed predates spin-stack/spin#4766: there any session of a
    # person with no passkey registers their first, so the smoke's is deleted with itself and the
    # password sign-in chose is the walk's. Once one that has it is out, this goes, and with it
    # hack/enroll's -delete.
    go run hack/enroll/main.go -delete -endpoint "${SPIN_ENDPOINT}" -token-file "${RUNNER_TEMP}/session-token" \
      -passkey "${RUNNER_TEMP}/passkey.json"
  else
    echo "::error::the control plane's machine printed no one-time password for the walk, but:"
    sed -E 's/[A-Z2-7]{26}/[a password]/g' <<< "${said}"
    exit 1
  fi
  # shellcheck disable=SC2153 # the owner's, beside the walker's: two names, both the workflow's
  local to=(-r "${WALK_AGE_RECIPIENT}")
  if [ -n "${WALKER_AGE_RECIPIENT:-}" ]; then
    to+=(-r "${WALKER_AGE_RECIPIENT}")
  fi
  mkdir -p "${RUNNER_TEMP}/walk"
  age "${to[@]}" -o "${RUNNER_TEMP}/walk/sign-in.json.age" "${RUNNER_TEMP}/walk.json"
  rm "${RUNNER_TEMP}/walk.json"
}

# A procedure of the control plane, sent the JSON on stdin with any curl arguments after its name,
# its answer on stdout. A refusal is said with the control plane's reason, which curl -f drops.
spin-rpc() {
  local out status
  out=$(curl -sS -w '\n%{http_code}' -H 'Content-Type: application/json' "${@:2}" --data-binary @- "${SPIN_ENDPOINT}/$1")
  status=${out##*$'\n'}
  out=${out%$'\n'*}
  if [ "${status}" != 200 ]; then
    echo "::warning::$1 answered ${status}: ${out}" >&2
    return 1
  fi
  printf '%s\n' "${out}"
}

# The walk's member's identity provider, made at the start of a held run, minutes before member
# hands it to the installation: a Cognito user pool of its own and its domain. Inside the VPC a new
# pool's domain resolves only minutes after Cognito calls it active and the runner reaches it. Run
# 47445809343 made one and handed it over at 23:29; the control plane's resolver gave it no IPv4
# address at 23:33, so the member's sign-in failed at the token exchange, and no address at all at
# 23:37, and has answered since 23:40. The removal finds the pool by its name
# (fresh-install-remove.sh), whatever the installation's state says.
walk-pool() {
  set -euo pipefail
  local pool
  pool=$(aws cognito-idp create-user-pool --pool-name "spin-${TF_VAR_name}-walk" --username-attributes email \
    --admin-create-user-config AllowAdminCreateUserOnly=true --user-pool-tags "${TF_VAR_tags}" \
    --query UserPool.Id --output text)
  aws cognito-idp create-user-pool-domain --user-pool-id "${pool}" --domain "spin-${TF_VAR_name}-walk-${GITHUB_RUN_ID}" \
    --managed-login-version 1 > /dev/null
  echo "WALK_POOL=${pool}" >> "${GITHUB_ENV:-/dev/stdout}"
  echo "WALK_POOL_MADE=$(date +%s)" >> "${GITHUB_ENV:-/dev/stdout}"
}

# The walk's member, who signs in through an identity provider as anybody but the first
# administrator does: an installation has no password account but theirs (spin-stack/spin#2252).
# The provider is walk-pool's Cognito user pool, its one user the member, with an address under
# the installation's domain and a password made here, so the walk needs no account anybody made by
# hand and keeps none past the run (fresh-install-remove.sh deletes the pool). It is the
# installation's provider before the hold, checked as far as a browser goes before the person
# types: the control plane reads its configuration, and Cognito takes the client and the callback
# and shows its login page. Whether the member may log in stays the administrator's to say, from
# the dashboard. Their address and password join the walk's sign-in, as member.
member() {
  set -euo pipefail
  umask 077
  local email password pool domain issuer out client secret token provider auth login wait
  email="member@${TF_VAR_domain}"
  password="Aa1!$(openssl rand -hex 24)"
  echo "::add-mask::${password}"
  pool=${WALK_POOL}
  domain="spin-${TF_VAR_name}-walk-${GITHUB_RUN_ID}"
  issuer="https://cognito-idp.${AWS_REGION}.amazonaws.com/${pool}"
  out=$(aws cognito-idp create-user-pool-client --user-pool-id "${pool}" --client-name spin --generate-secret \
    --allowed-o-auth-flows-user-pool-client --allowed-o-auth-flows code --allowed-o-auth-scopes openid email profile \
    --supported-identity-providers COGNITO --callback-urls "${SPIN_ENDPOINT}/auth/callback" \
    --query 'UserPoolClient.[ClientId,ClientSecret]' --output text)
  read -r client secret <<< "${out}"
  echo "::add-mask::${secret}"
  aws cognito-idp admin-create-user --user-pool-id "${pool}" --username "${email}" --message-action SUPPRESS \
    --user-attributes "Name=email,Value=${email}" Name=email_verified,Value=true "Name=name,Value=Walk Member" > /dev/null
  aws cognito-idp admin-set-user-password --user-pool-id "${pool}" --username "${email}" --password "${password}" --permanent

  # The control plane looks the domain up first when it is given the provider below, which waits
  # until the domain is 15 minutes old (walk-pool says why). The steps between walk-pool and here
  # took 6 minutes in run 47445809343, so a run as fast waits 9.
  wait=$((WALK_POOL_MADE + 900 - $(date +%s)))
  if [ "${wait}" -gt 0 ]; then
    echo "the walk's identity provider's domain is resolved inside the VPC once it is 15 minutes old: waiting ${wait} s"
    sleep "${wait}"
  fi

  # A new pool's domain comes up a minute or more after it is made, and the control plane's discovery
  # looks up the token endpoint's host on that domain. Run 47432349721 asked at once, and the sign-in
  # was refused with a 400. The control plane is asked only once Cognito says the domain is active and
  # the token endpoint its configuration names answers here, so its resolver never keeps an answer
  # that the name does not exist.
  for _ in $(seq 30); do
    if [ "$(aws cognito-idp describe-user-pool-domain --domain "${domain}" --query DomainDescription.Status --output text)" = ACTIVE ] &&
      token=$(curl -fsS "${issuer}/.well-known/openid-configuration" | jq -er .token_endpoint) &&
      curl -sS -o /dev/null "${token}"; then
      break
    fi
    sleep 10
  done

  printf 'Authorization: Bearer %s\n' "$(cat "${RUNNER_TEMP}/session-token")" > "${RUNNER_TEMP}/bearer"
  provider=$(jq -n --arg i "${issuer}" --arg c "${client}" --arg s "${secret}" \
    '{name: "Cognito", providerType: "oidc", issuerUrl: $i, clientId: $c, clientSecret: $s}' |
    spin-rpc spin.v1.TeamService/CreateIdentityProvider -H "@${RUNNER_TEMP}/bearer" | jq -r '.provider.id // empty') ||
    provider=""
  rm "${RUNNER_TEMP}/bearer"
  [ -n "${provider}" ]

  # Asked again for a minute: the control plane's resolver may be behind the runner's.
  for _ in $(seq 6); do
    if auth=$(jq -n --arg p "${provider}" '{identityProviderId: $p}' | spin-rpc spin.v1.AuthService/StartLogin |
      jq -r '.authUrl // empty') && [ -n "${auth}" ]; then
      break
    fi
    sleep 10
  done
  if [ -z "${auth}" ]; then
    echo "::error::the control plane will not start a sign-in with the walk's provider: its answers are above"
    exit 1
  fi
  login=$(curl -sS -o /dev/null -w '%{redirect_url}' "${auth}")
  case "${login}" in
    */login\?*) echo "the member signs in at Cognito's login page, which the control plane sends them to" ;;
    *)
      echo "::error::Cognito does not show the member its login page: the sign-in goes to '${login}'"
      exit 1
      ;;
  esac

  jq --arg e "${email}" --arg p "${password}" '. + {member: {email: $e, password: $p, provider: "Cognito"}}' \
    "${RUNNER_TEMP}/walk.json" > "${RUNNER_TEMP}/walk.json.new"
  mv "${RUNNER_TEMP}/walk.json.new" "${RUNNER_TEMP}/walk.json"
}

# The OpenSSH the smoke's key and ssh need: a workspace takes an ssh-mldsa44-ed25519 key alone,
# which the runner's own OpenSSH, 10.2p1, cannot make. Built from versions.yaml's openssh-source
# (hack/openssh) into OPENSSH_DEBS, unless the run's cache put them there already, and put in place
# of the runner's. openssh-key is what the packages are built from, as the cache's key: another
# Dockerfile or pin is another key, and a build again.
openssh-key() {
  set -euo pipefail
  echo "key=openssh-$({ cat hack/openssh/Dockerfile; versions args ubuntu openssh-source; } | sha256sum | cut -c1-16)" \
    >> "${GITHUB_OUTPUT:-/dev/stdout}"
}

openssh() {
  set -euo pipefail
  local debs="${OPENSSH_DEBS:?the directory the packages are kept in}"
  if ! compgen -G "${debs}/openssh-client_*.deb" > /dev/null; then
    # shellcheck disable=SC2046 # the build arguments, one word each
    docker buildx build --file hack/openssh/Dockerfile --target debs \
      $(versions args ubuntu openssh-source) --build-arg OPENSSH_SOURCE_URL="$(versions url openssh-source)" \
      --output "type=local,dest=${debs}" hack/openssh
  fi
  sudo -n bash hack/openssh/install.sh "${debs}"
}

# `spin smoke` as the administrator signed in, with a key of their own, added with a passkey
# (hack/enroll): `spin ssh-key add` confirms it in a browser, which a run has none of.
smoke() {
  set -euo pipefail
  local key="${RUNNER_TEMP}/spin-home/.ssh/id_mldsa44_ed25519"
  mkdir -m 700 "${RUNNER_TEMP}/spin-home" "${RUNNER_TEMP}/spin-home/.ssh"
  ssh-keygen -q -t mldsa44-ed25519 -N '' -C fresh-install -f "${key}"
  go run hack/enroll/main.go -endpoint "${SPIN_ENDPOINT}" -token-file "${RUNNER_TEMP}/session-token" -key "${key}.pub" \
    -passkey "${RUNNER_TEMP}/passkey.json"
  as-admin
  local status=0 failed why
  spin -o json smoke --timeout 20m > "${RUNNER_TEMP}/smoke.json" || status=$?
  jq . "${RUNNER_TEMP}/smoke.json" || cat "${RUNNER_TEMP}/smoke.json"
  if [ "${status}" -ne 0 ]; then
    failed=$(jq -r '[.steps[]? | select(.error) | .step] | join(", ")' "${RUNNER_TEMP}/smoke.json" 2> /dev/null || true)
    case "${status}" in
      69) why="the installation did not answer" ;;
      70) why="a scenario failed: ${failed}" ;;
      77) why="the session was refused" ;;
      *) why="it could not run as configured" ;;
    esac
    echo "::error::spin smoke exited ${status}: ${why}"
    exit "${status}"
  fi
}

# The spin CLI as the administrator the smoke signed in: their session, and the key smoke made.
as-admin() {
  export HOME="${RUNNER_TEMP}/spin-home"
  SPIN_TOKEN=$(cat "${RUNNER_TEMP}/session-token")
  export SPIN_TOKEN
}

# The upgrade's workspace, made on the release it starts from once that release's smoke passed: a
# file written in it, and suspended, as a person's is when the release changes under them. Its
# key's home is put aside, so the next release's smoke makes a key of its own the way that release
# adds one.
keep() {
  set -euo pipefail
  as-admin
  local marker
  marker=$(openssl rand -hex 16)
  # The CLI here is the release before's, so it speaks either create: up to v20261125.01 the name
  # is --name and waiting is --wait; from v20261201.01 the name is the argument and waiting the
  # default, and an older create given an argument ignores it and makes up a name.
  if spin workspace create --help | grep -q -- '--name'; then
    spin workspace create --name upgrade-kept --wait
  else
    spin workspace create upgrade-kept
  fi
  spin exec upgrade-kept -- sh -c "printf %s ${marker} > /root/upgrade-marker && sync"
  spin workspace suspend upgrade-kept
  printf '%s' "${marker}" > "${RUNNER_TEMP}/upgrade-marker"
  mv "${RUNNER_TEMP}/spin-home" "${RUNNER_TEMP}/spin-home-before"
}

# The update as the README says it, from this commit: the module moved, spin_version the newest
# release, an apply, then each machine's replacement waited out by what update_status asks. The
# steps from here on are this commit's.
upgrade() {
  set -euo pipefail
  export TF_VAR_spin_version=${UPGRADE_TO}
  {
    echo "TF_VAR_spin_version=${UPGRADE_TO}"
    echo "FRESH_INSTALL_BEFORE="
  } >> "${GITHUB_ENV:-/dev/stdout}"
  # Bootstrap's state is the file the commit that applied it left, and its output is the init.
  cp "${FRESH_INSTALL_BEFORE}/bootstrap/terraform.tfstate" bootstrap/
  # This checkout's bootstrap was never initialised - its step ran in the commit before's - and
  # reading an output takes the providers the lock file names.
  tofu -chdir=bootstrap init -lockfile=readonly
  # The machines this replaces, while AWS still says their addresses: posture judges their calls too.
  mkdir -p "${RUNNER_TEMP}/posture"
  run-instances > "${RUNNER_TEMP}/posture/instances-before-upgrade.json"
  (installation)
  cd examples/complete
  local group status reason
  for group in $(tofu output -json update_status | jq -r 'keys[]'); do
    while :; do
      read -r status reason < <(aws autoscaling describe-instance-refreshes --auto-scaling-group-name "${group}" \
        --max-records 1 --query 'InstanceRefreshes[0].[Status,StatusReason]' --output text)
      case "${status}" in
        Successful) break ;;
        # "" is a describe that failed, asked again: the step's timeout is what ends a wait.
        "" | None | Pending | InProgress | Baking) sleep 30 ;;
        *)
          echo "::error::${group}'s replacement ended ${status}: ${reason}"
          exit 1
          ;;
      esac
    done
    echo "${group} is replaced"
  done
}

# The upgrade's workspace, on the newest release: started, and the file written before the release
# changed still there - its database row, its volume and its disk carried across.
kept() {
  set -euo pipefail
  as-admin
  local want got
  want=$(cat "${RUNNER_TEMP}/upgrade-marker")
  # The newest release's CLI, which waits for a start by default and has no --wait. Its deadline
  # follows the server's and can move past the step's 30 minutes, so the wait is bounded here and
  # the evidence still prints.
  if ! timeout 20m spin workspace start upgrade-kept; then
    kept-evidence
    echo "::error::the workspace made before the upgrade did not start on the newest release (spin-stack/spin#1332)"
    exit 1
  fi
  got=$(spin exec upgrade-kept -- cat /root/upgrade-marker)
  if [ "${got}" != "${want}" ]; then
    echo "::error::the workspace made before the upgrade holds '${got}' in /root/upgrade-marker, not '${want}'"
    exit 1
  fi
  echo "upgrade-kept came through the upgrade with its file"
}

run-instances() {
  aws ec2 describe-instances --filters "Name=tag:spin:run,Values=${GITHUB_RUN_ID}"
}

# What AWS says of what the run made, which no plan can: each instance's metadata options and boot
# mode, its volumes, what the runner's role may do (the policy simulator, the permissions boundary
# included) and what it did (CloudTrail). The judging is hack/posture/*.jq, which
# hack/posture-test.sh holds to recorded answers; every broken promise is said before the step fails.
posture() {
  set -euo pipefail
  local dir="${RUNNER_TEMP}/posture" broken="" ids runners runner name role partition account group ips id key
  mkdir -p "${dir}"
  run-instances > "${dir}/instances.json"
  ids=$(jq -r '[.Reservations[].Instances[].InstanceId] | join(",")' "${dir}/instances.json")
  runners=$(jq -r '[.Reservations[].Instances[] | select(any(.Tags[]?; .Key == "spin:role" and .Value == "runner")) | .InstanceId] | join(" ")' "${dir}/instances.json")
  if [ -z "${ids}" ] || [ -z "${runners}" ]; then
    echo "::error::no instance, or no runner, carries spin:run=${GITHUB_RUN_ID}: the posture has nothing to judge"
    exit 1
  fi
  broken+=$(jq -r -f hack/posture/instances.jq "${dir}/instances.json")$'\n'
  aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=${ids}" > "${dir}/volumes.json"
  key=$(aws kms describe-key --key-id "alias/spin-${TF_VAR_name}-disks" --query KeyMetadata.Arn --output text)
  broken+=$(jq -r -f hack/posture/volumes.jq --arg key "${key}" "${dir}/volumes.json")$'\n'

  runner=${runners%% *}
  name=$(jq -r -f hack/posture/runner.jq "${dir}/instances.json")
  if [ -z "${name}" ]; then
    echo "::error::no runner of ${GITHUB_RUN_ID} has an instance profile: there is no role to ask about"
    exit 1
  fi
  role=$(aws iam get-instance-profile --instance-profile-name "${name}" --query 'InstanceProfile.Roles[0].Arn' --output text)
  partition=$(cut -d: -f2 <<< "${role}")
  account=$(cut -d: -f5 <<< "${role}")
  group="arn:${partition}:logs:${AWS_REGION}:${account}:log-group:/spin/${TF_VAR_name}/boot"
  aws iam simulate-principal-policy --policy-source-arn "${role}" --action-names logs:CreateLogStream logs:PutLogEvents \
    --resource-arns "${group}:log-stream:runner/boot/${runner}" > "${dir}/allowed.json"
  broken+=$(jq -r -f hack/posture/reach.jq --arg want allowed "${dir}/allowed.json")$'\n'
  # shellcheck disable=SC2046 # one action a word
  aws iam simulate-principal-policy --policy-source-arn "${role}" --resource-arns '*' \
    --action-names $(sed -e 's/#.*//' hack/posture/runner-denied.txt) > "${dir}/denied.json"
  broken+=$(jq -r -f hack/posture/reach.jq --arg want denied "${dir}/denied.json")$'\n'
  aws iam simulate-principal-policy --policy-source-arn "${role}" --action-names logs:CreateLogStream logs:PutLogEvents \
    --resource-arns "${group}:log-stream:control-plane/boot/i-0" "${group}:log-stream:proxy/boot/i-0" > "${dir}/others-boots.json"
  broken+=$(jq -r -f hack/posture/reach.jq --arg want denied "${dir}/others-boots.json")$'\n'

  # A runner's role is a session named for its instance. CloudTrail's management events reach it
  # minutes late: by now the runner has booted, joined and run the smoke's workspace.
  ips=$(jq -s -c -f hack/posture/addresses.jq "${dir}"/instances*.json)
  for id in ${runners}; do
    aws cloudtrail lookup-events --lookup-attributes "AttributeKey=Username,AttributeValue=${id}" \
      --start-time "$(date -u -d '-4 hours' +%FT%TZ)" > "${dir}/trail-${id}.json"
    broken+=$(jq -r -f hack/posture/trail.jq --argjson ips "${ips}" "${dir}/trail-${id}.json")$'\n'
    {
      echo "### What runner ${id}'s role did"
      echo
      jq -r '[.Events[].CloudTrailEvent | fromjson | "\(.eventSource) \(.eventName)"] | group_by(.) | .[] | "- \(.[0]) ×\(length)"' "${dir}/trail-${id}.json"
      echo
    } >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
  done

  broken=$(grep -v '^$' <<< "${broken}" || true)
  if [ -n "${broken}" ]; then
    while read -r line; do echo "::error::${line}"; done <<< "${broken}"
    exit 1
  fi
  echo "the instances, their volumes and the runner's role are what the modules promise"
}

# A runner looked at from inside, as root, while a workspace runs on it: hack/host-check.sh, through
# an incident's host shell (`spin admin shell open --incident`), which the control plane records and
# which retires the runner once it ends - the run removes everything next. The script goes over
# the shell's terminal as base64, in lines short enough for a terminal's line discipline, and what
# comes back is judged by its CHECK lines and its last.
host-check() {
  set -euo pipefail
  as-admin
  local runner b64 out="${RUNNER_TEMP}/host-check.out" failed
  spin workspace create host-check
  # The runner the workspace names, not a runner list's workspace count: that count is the
  # runner's last heartbeat, which may not have seen a machine that has just started.
  runner=$(spin -o json workspace get host-check | jq -r 'select(.hostConnected) | .hostId // empty')
  if [ -z "${runner}" ]; then
    echo "::error::the host-check workspace names no connected runner: there is no machine to look at"
    exit 1
  fi
  b64=$(base64 -w 0 hack/host-check.sh)
  {
    for ((i = 0; i < ${#b64}; i += 1000)); do
      printf 'printf %%s %s >> /run/host-check.b64\n' "${b64:i:1000}"
    done
    printf 'base64 -d /run/host-check.b64 | bash; rm -f /run/host-check.b64; exit\n'
  } | spin admin shell open "${runner}" --incident --minutes 10 \
    --reason "fresh install ${GITHUB_RUN_ID:-}: what keeps a machine from the host's role, looked at on EC2" | tr -d '\r' > "${out}" || true
  grep -E '^(CHECK|INFO) ' "${out}" || true
  if ! grep -qx 'HOST-CHECK-END' "${out}"; then
    echo "::error::the host check did not finish on runner ${runner}: its session's output is above and in ${out}"
    exit 1
  fi
  failed=$(grep -E '^CHECK [^ ]+ FAIL ' "${out}" || true)
  if [ -n "${failed}" ]; then
    while read -r line; do echo "::error::${line#CHECK }"; done <<< "${failed}"
    exit 1
  fi
  echo "runner ${runner}: every check held"
}

# What the installation says of a kept workspace that did not start, before the run removes it: the
# workspace, its history, the disks runners refuse, the runners and the installation's health, and
# the control plane's own lines on it and its disks (spin-stack/spin#1332). None stops the others.
kept-evidence() {
  local workspace
  spin -o json workspace get upgrade-kept || true
  spin workspace history upgrade-kept || true
  spin admin volume refused || true
  spin admin runner list || true
  spin admin health || true
  workspace=$(spin -o json workspace get upgrade-kept | jq -r .id) || return 0
  controlplane-journal "${workspace}|volume|clone|restor|refus|retired|revoked"
}

# The last hour of the control plane's journal that matches $1, an extended regular expression.
controlplane-journal() {
  local cp id
  cp=$(aws ec2 describe-instances --filters "Name=tag:spin:run,Values=${GITHUB_RUN_ID}" "Name=tag:spin:role,Values=controlplane" \
    "Name=instance-state-name,Values=running" --query 'Reservations[0].Instances[0].InstanceId' --output text) || return 0
  id=$(aws ssm send-command --instance-ids "${cp}" --document-name AWS-RunShellScript \
    --parameters "commands=[\"journalctl -u spin-controlplane --no-pager -o cat --since -60min | grep -iE '$1' | tail -300\"]" \
    --query Command.CommandId --output text) || return 0
  aws ssm wait command-executed --command-id "${id}" --instance-id "${cp}" || true
  aws ssm get-command-invocation --command-id "${id}" --instance-id "${cp}" --query StandardOutputContent --output text || true
}

# What each machine's boot said and each group's update did, by the commands the installation's
# outputs give: one that fails does not hide the rest.
why() {
  cd examples/complete
  tofu output -json boot_log | jq -r '.[] | rtrimstr(" --follow")' | while read -r cmd; do eval "${cmd}" || true; done
  tofu output -json update_status | jq -r '.[]' | while read -r cmd; do eval "${cmd}" || true; done
}

# What the control plane logged of a failure: the CLI is told only that a session did not open. A step
# of its own and never the redirect's: before the upgrade, smoke and why are an older commit's.
why-controlplane() {
  controlplane-journal 'could not|failed|refus|runner.*connect'
}

case "${1:-}" in
  release | previous | openssh-key | openssh | cli | cost | domain | bootstrap | installation | delegate | undelegate | wait-machines | sign-in | smoke | posture | walk-pool | member | walk | host-check | keep | upgrade | kept | why | why-controlplane) "$1" ;;
  *)
    echo "usage: $0 release|previous|openssh-key|openssh|cli|cost|domain|bootstrap|installation|delegate|undelegate|wait-machines|sign-in|smoke|posture|walk-pool|member|walk|host-check|keep|upgrade|kept|why|why-controlplane" >&2
    exit 2
    ;;
esac

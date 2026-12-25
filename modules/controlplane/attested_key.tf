# The control plane's encryption key - which opens everything its database seals - is made at every
# start, and only by a machine that proves the image it booted (spin's
# internal/installation/attestedkey). It is an ECDH secret between this KMS key and a fixed peer,
# which KMS answers through DeriveSharedSecret only to a NitroTPM attestation document whose PCRs
# are this release's image's, and then encrypted to a key only that machine holds. Nothing stores
# the key: not SSM, not this state, not a ciphertext of it. This apply never sees it.
#
# So the key is this KMS key: a new one is a database nothing can open, which is why it is never
# destroyed by a plan.

locals {
  # Each role's builds of this release, oldest first: a release is built again when what is under
  # spin moves - a kernel, a package - and each build is a revision, r1, r2 and on. The catalog's
  # are those its release signed and has not revoked (data.spin_release, instance.tf); images of
  # your own name their own (image_measurements). Each role's image measures its own PCRs - it is
  # signed by its own key - so the control plane's key is answered to the control plane's builds
  # alone, a host joins only as the runner's, and the proxy is given its token only as the proxy's.
  builds_of = { for role in local.roles : role => (
    var.image_measurements != null ? [for b in var.image_measurements[role] : {
      pcr4 = b.pcr4, pcr7 = b.pcr7, pcr12 = b.pcr12, statement = b.statement, bundle = b.bundle, revoked = b.revoked
    }] :
    length(var.image_ids) > 0 ? [] : [for b in data.spin_release.this[0].builds[role] : {
      pcr4 = b.pcr4, pcr7 = b.pcr7, pcr12 = b.pcr12, statement = b.statement, bundle = b.bundle, revoked = null
    }]
  ) }
  # The builds a machine of each role may prove it booted: every one not revoked, so a machine of an
  # earlier build still running when a later one is published goes on until it is replaced.
  trusted_of = { for role, builds in local.builds_of : role => [for b in builds : b if try(b.revoked == null || b.revoked == "", true)] }
  # The PCRs alone: what the KMS key policies and the proxy's join hold a machine to, a set each.
  pcrs_of = { for role, builds in local.trusted_of : role => [for b in builds : { for pcr in ["pcr4", "pcr7", "pcr12"] : pcr => b[pcr] }] }
  # What the control plane's key, the proxy's token and the runners' keys are answered to besides: the
  # builds of a release a machine of the role still runs. An update moves the key at once and replaces the machine after, so
  # until the new one leads - and after a rollback, when it never does - the old one has to open the
  # database (#193). Once it is gone the next plan drops its builds. A runner of the release before opens
  # its workspaces' keys (volume_keys.tf, identity.tf) and joins the new control plane
  # (host_attestation.runner, config.tf) as long as it runs: its workspaces go on there until it is
  # empty (spin-stack/spin#4147).
  still_trusted_of = { for role, builds in local.still_signed_of : role => [for b in builds : { for pcr in ["pcr4", "pcr7", "pcr12"] : pcr => b[pcr] }] }
  # The same, with what their release signed of each (signed_of).
  still_signed_of = { for role, releases in local.still_running : role => flatten([
    for release in releases : [for b in data.spin_release.running[release].builds[role] : { for k in ["pcr4", "pcr7", "pcr12", "statement", "bundle"] : k => b[k] }]
  ]) }
  # A writer's builds - the runner's, the control plane's - with what their release signed of each:
  # the statement of its PCRs and the bundle that signs it, which a writer's record carries for a
  # verifier to hold the machine's document to (spin F6b). Its image's own publisher signs it, so a
  # control plane that is told other PCRs is not believed by a verifier.
  signed_of = { for role in ["control-plane", "runner"] : role => [
    for b in local.trusted_of[role] : { for k in ["pcr4", "pcr7", "pcr12", "statement", "bundle"] : k => try(b[k], null) }
  ] }
  # The newest build of each role is the image this installation boots, and one revoked - the
  # catalog's revocation, signed (spin-stack/ami's revoke.yml), or image_measurements' own - is a
  # release not installed: an installation on it is told on its next plan.
  revoked = var.image_measurements != null ? {
    for role, builds in local.builds_of : role => builds[length(builds) - 1].revoked
    if length(builds) > 0 && try(builds[length(builds) - 1].revoked != null && builds[length(builds) - 1].revoked != "", false)
  } : length(var.image_ids) > 0 ? {} : data.spin_release.this[0].revoked
}

# The control planes, proxies and runners running now, and the release each says it is of
# (spin:release, in its launch template). Read at every plan: none on a first install, two of one role while it is replaced.
# A machine from before the tag says none, and its release is not trusted. With images of your own there
# is no catalog to read a release's builds from: image_measurements lists the earlier ones.
locals {
  still_running = { for role, tag in { "control-plane" = "controlplane", proxy = "proxy", runner = "runner" } : role => setsubtract(
    [for m in data.aws_instance.running : m.tags["spin:release"] if m.tags["spin:role"] == tag], [local.release]
  ) }
}

data "aws_instances" "running" {
  instance_state_names = ["pending", "running"]
  filter {
    name   = "tag:spin:installation"
    values = [local.name]
  }
  filter {
    name   = "tag:spin:role"
    values = ["controlplane", "proxy", "runner"]
  }
  filter {
    name   = "tag-key"
    values = ["spin:release"]
  }
}

data "aws_instance" "running" {
  for_each    = length(var.image_ids) > 0 ? toset([]) : toset(data.aws_instances.running.ids)
  instance_id = each.key
}

data "spin_release" "running" {
  for_each = setunion(values(local.still_running)...)
  version  = each.key
}

# No rotation of this KMS key: KMS rotates no asymmetric key, and a new key-agreement key would be a
# new secret and a database nothing can open. The control plane's key is rotated by a new version
# (encryption_key_versions): spin agrees each version with this one key through a peer of its own,
# so a rotation is a list edit and an apply, and no new KMS key.
#trivy:ignore:AWS-0065
resource "aws_kms_key" "encryption" {
  description              = "${local.name}: agrees the control plane's encryption key with an attested machine"
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage                = "KEY_AGREEMENT"
  deletion_window_in_days  = 30
  policy                   = data.aws_iam_policy_document.encryption_key.json
  tags                     = merge(local.tags, { "spin:role" = "controlplane" })
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = length(local.revoked) == 0
      error_message = "${local.release} is revoked, and is not installed: ${join("; ", [for role, why in local.revoked : "the newest build of its ${role} image: ${why}"])}. Move this module's spin_version to a release that is not, or publish a build of it that replaces the revoked one."
    }
    precondition {
      condition     = length(local.pcrs_of["control-plane"]) > 0
      error_message = length(var.image_ids) > 0 ? "image_ids names images of your own: image_measurements are their PCRs, and the control plane's are what its key is answered to." : "${local.release} has no build of its control plane's image the catalog trusts: a machine of it could not attest, and the control plane would have no key. Publish one (spin-stack/ami), or give its manifest's PCRs as image_measurements."
    }
  }
}

resource "aws_kms_alias" "encryption" {
  name          = "alias/spin-${local.name}-encryption"
  target_key_id = aws_kms_key.encryption.key_id
}

# No statement answers the key to anything but an attested control plane - not the account, not an
# IAM policy: a key policy that let IAM grant DeriveSharedSecret would let any principal it is
# granted to have the secret in the clear, with no attestation at all.
data "aws_iam_policy_document" "encryption_key" {
  # The account keeps the key: who may see it, change its policy, tag or delete it. Not use it.
  statement {
    sid    = "TheAccountKeepsTheKey"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${local.account}:root"]
    }
    actions = [
      "kms:Describe*", "kms:List*", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:GetPublicKey",
      "kms:PutKeyPolicy", "kms:TagResource", "kms:UntagResource", "kms:CreateAlias", "kms:UpdateAlias",
      "kms:DeleteAlias", "kms:EnableKey", "kms:DisableKey", "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion", "kms:UpdateKeyDescription",
    ]
    resources = ["*"]
  }
  # The control plane's role, from a machine whose NitroTPM reports a build of this release's image, or
  # of one a control plane still runs:
  # its kernel and command line (PCR4, PCR12) and the Secure Boot keys that checked them (PCR7). A
  # statement per build, its three PCRs together: one build's PCR4 with another's PCR12 is no image.
  dynamic "statement" {
    for_each = concat(local.pcrs_of["control-plane"], local.still_trusted_of["control-plane"])
    content {
      sid    = "OnlyAnAttestedControlPlane${statement.key + 1}"
      effect = "Allow"
      principals {
        type        = "AWS"
        identifiers = [aws_iam_role.controlplane.arn]
      }
      actions   = ["kms:DeriveSharedSecret"]
      resources = ["*"]
      condition {
        test     = "StringEquals"
        variable = "kms:KeyAgreementAlgorithm"
        values   = ["ECDH"]
      }
      condition {
        test     = "StringEquals"
        variable = "kms:RecipientAttestation:NitroTPMPCR4"
        values   = [statement.value.pcr4]
      }
      condition {
        test     = "StringEquals"
        variable = "kms:RecipientAttestation:NitroTPMPCR7"
        values   = [statement.value.pcr7]
      }
      condition {
        test     = "StringEquals"
        variable = "kms:RecipientAttestation:NitroTPMPCR12"
        values   = [statement.value.pcr12]
      }
    }
  }
  # And whatever a later edit of this policy allows, never without an attestation document: the
  # secret in the clear is the installation.
  statement {
    sid    = "NeverWithoutAttestation"
    effect = "Deny"
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    actions   = ["kms:DeriveSharedSecret"]
    resources = ["*"]
    condition {
      test     = "Null"
      variable = "kms:RecipientAttestation:NitroTPMPCR7"
      values   = ["true"]
    }
  }
}

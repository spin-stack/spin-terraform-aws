# Every EBS volume made in this account and region is encrypted, whoever makes it: an
# installation's machines name its own key (modules/controlplane/disks.tf), and anything else gets
# the account's aws/ebs. Here rather than in an installation, since it is the account's setting in
# the region: a second installation would share it, and the destroy of either would turn it off.
# The default key stays aws/ebs for the same reason: two installations' keys cannot both be it.
#
# Not in a region this account publishes Spin OS in: a snapshot written there would be encrypted,
# and AWS shares no encrypted snapshot publicly. publish_regions says which those are for every
# bootstrap in the account, the ones that make no publish role too: the setting is the region's,
# not the bootstrap's. With none named, the publish roles made here publish in this region.
locals {
  publishes_here = length(var.publish_regions) > 0 ? contains(var.publish_regions, var.region) : length(var.image_publishers) > 0
}

resource "aws_ebs_encryption_by_default" "this" {
  count   = local.publishes_here ? 0 : 1
  enabled = true
}

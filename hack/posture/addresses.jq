# Every address the installation's machines had, for trail.jq's $ips. AWS answers a terminated instance
# without its addresses, and an upgrade terminates machines whose calls the trail still holds, so the
# answer from before the upgrade is read beside the current one. Input: ec2 describe-instances, slurped.
[.[].Reservations[].Instances[] | .PrivateIpAddress, .PublicIpAddress | select(.)] | unique

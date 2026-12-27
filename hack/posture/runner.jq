# A runner whose role can still be asked for: its instance profile's name. AWS answers a terminated
# instance without its profile, and an upgrade leaves the runners it replaced in the answer for an hour.
# Input: ec2 describe-instances.
[.Reservations[].Instances[]
  | select(any(.Tags[]?; .Key == "spin:role" and .Value == "runner"))
  | .IamInstanceProfile.Arn // empty]
| if . == [] then empty else .[0] | split("/") | last end

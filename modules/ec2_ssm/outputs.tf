output "instance_id" {
  description = "ID of the hardened Ubuntu 24.04 EC2 lab instance."
  value       = aws_instance.ssm_lab.id
}

output "security_group_id" {
  description = "ID of the zero-inbound, TCP 443 egress-only security group."
  value       = aws_security_group.ssm_ec2.id
}

output "subnet_placement" {
  description = "Whether the EC2 instance was placed in a public (no NAT) or private (NAT enabled) subnet."
  value       = local.subnet_placement
}

output "ssm_connect_command" {
  description = "Copy-paste command to connect via AWS Systems Manager Session Manager (no SSH needed)."
  value       = "aws ssm start-session --target ${aws_instance.ssm_lab.id} --region ${data.aws_region.current.region}"
}

output "nat_gateway_id" {
  description = "ID of the single-AZ NAT Gateway (null when enable_nat = false)."
  value       = try(aws_nat_gateway.main[0].id, null)
}

output "nat_eip_public_ip" {
  description = "Public Elastic IPv4 attached to the NAT Gateway (null when enable_nat = false)."
  value       = try(aws_eip.nat[0].public_ip, null)
}

output "nat_private_route_id" {
  description = "ID of the private route table 0.0.0.0/0 NAT route (null when enable_nat = false)."
  value       = try(aws_route.private_nat[0].id, null)
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer (null when enable_alb = false)."
  value       = try(aws_lb.main[0].arn, null)
}

output "alb_dns_name" {
  description = "DNS hostname of the Application Load Balancer (null when enable_alb = false)."
  value       = try(aws_lb.main[0].dns_name, null)
}

output "alb_security_group_id" {
  description = "ID of the ALB security group (null when enable_alb = false)."
  value       = try(aws_security_group.alb[0].id, null)
}

output "alb_target_group_arn" {
  description = "ARN of the starter ALB target group (null when enable_alb = false)."
  value       = try(aws_lb_target_group.starter[0].arn, null)
}

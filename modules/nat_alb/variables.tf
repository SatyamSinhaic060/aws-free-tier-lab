variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "vpc_id" {
  description = "ID of the lab VPC from modules/networking."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block used to scope ALB outbound target traffic."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs from modules/networking (NAT uses [0]; ALB spans all)."
  type        = list(string)
}

variable "private_route_table_id" {
  description = "Private route table ID from modules/networking to attach the NAT default route."
  type        = string
}

variable "enable_nat" {
  description = "COST WARNING (~$36+/mo incl. Elastic IP): Enable single-AZ NAT Gateway independently of ALB."
  type        = bool
  default     = false
}

variable "enable_alb" {
  description = "COST WARNING (~$18+/mo + LCU): Enable Application Load Balancer independently of NAT Gateway."
  type        = bool
  default     = false
}

variable "alb_allowed_cidrs" {
  description = "List of IPv4 CIDRs allowed to reach ALB port 80 (default empty = zero inbound access). Put your own /32 IP in terraform.tfvars when testing."
  type        = list(string)
  default     = []
}

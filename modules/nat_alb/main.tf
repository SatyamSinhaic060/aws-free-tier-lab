# ==============================================================================
# COST WARNING — LAYER 2 (CREDIT-FUNDED, OFF BY DEFAULT)
# ==============================================================================
# Both resources are independently toggled so EKS/private EC2 can turn on NAT
# without creating an ALB (and vice versa):
#   - NAT Gateway (1 AZ) + Elastic IP: ~$0.045-$0.059/hr + $0.005/hr EIP + data
#     (~$36-$47/mo if left running idle!)
#   - Application Load Balancer: ~$0.0225-$0.025/hr + LCU (~$16-$18+/mo idle!)
# Toggle `enable_nat = false` and `enable_alb = false` immediately after labs!
# ==============================================================================

locals {
  alb_name = substr("${var.project_name}-alb", 0, 32)
  tg_name  = substr("${var.project_name}-tg", 0, 32)
}

# ==============================================================================
# 1. Single-AZ NAT Gateway + Elastic IP (count = var.enable_nat ? 1 : 0)
# ==============================================================================

resource "aws_eip" "nat" {
  count  = var.enable_nat ? 1 : 0
  domain = "vpc"

  tags = {
    Name = "${var.project_name}-nat-eip"
  }
}

resource "aws_nat_gateway" "main" {
  count             = var.enable_nat ? 1 : 0
  allocation_id     = aws_eip.nat[0].id
  subnet_id         = var.public_subnet_ids[0]
  connectivity_type = "public"

  tags = {
    Name = "${var.project_name}-nat-gw"
  }
}

resource "aws_route" "private_nat" {
  count                  = var.enable_nat ? 1 : 0
  route_table_id         = var.private_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[0].id
}

# ==============================================================================
# 2. Application Load Balancer (count = var.enable_alb ? 1 : 0)
# ==============================================================================

resource "aws_security_group" "alb" {
  count       = var.enable_alb ? 1 : 0
  name        = "${var.project_name}-alb-sg"
  description = "ALB security group using standalone v6 rules; zero inbound unless alb_allowed_cidrs is set."
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.project_name}-alb-sg"
  }
}

# Zero-trust by default: alb_allowed_cidrs defaults to [] (no 0.0.0.0/0 exposure).
# Add your own /32 IP in terraform.tfvars when testing the ALB.
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  for_each          = var.enable_alb ? toset(var.alb_allowed_cidrs) : toset([])
  security_group_id = aws_security_group.alb[0].id
  description       = "Allow HTTP port 80 from approved CIDR only"
  cidr_ipv4         = each.value
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_vpc" {
  count             = var.enable_alb ? 1 : 0
  security_group_id = aws_security_group.alb[0].id
  description       = "Allow outbound HTTP traffic strictly inside the lab VPC CIDR"
  cidr_ipv4         = var.vpc_cidr
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_lb" "main" {
  #checkov:skip=CKV_AWS_150:Deletion protection disabled so lab teardown works cleanly
  #checkov:skip=CKV_AWS_91:ALB access logging disabled to avoid extra S3 log storage costs on Free Plan
  #checkov:skip=CKV2_AWS_20:HTTP-to-HTTPS redirect omitted because no custom domain or ACM certificate is configured in this lab
  #checkov:skip=CKV2_AWS_28:WAFv2 Web ACL omitted to avoid extra monthly WAF charges in cost-capped lab
  count                      = var.enable_alb ? 1 : 0
  name                       = local.alb_name
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb[0].id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true # Mitigates HTTP request smuggling
  enable_deletion_protection = false

  tags = {
    Name = local.alb_name
  }
}

resource "aws_lb_target_group" "starter" {
  #checkov:skip=CKV_AWS_378:Starter lab target group uses HTTP inside the VPC; switch to HTTPS when backend TLS certs are deployed
  count       = var.enable_alb ? 1 : 0
  name        = local.tg_name
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:HTTP port 80 fixed-response listener used because no custom domain/ACM cert is provisioned in Free Plan lab
  #checkov:skip=CKV_AWS_103:TLS 1.2+ policy applies only to HTTPS listeners; see commented ACM HTTPS 443 example below
  count             = var.enable_alb ? 1 : 0
  load_balancer_arn = aws_lb.main[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "AWS Free Plan Security Lab ALB is healthy (replace with ACM HTTPS listener in production)."
      status_code  = "200"
    }
  }
}

# Optional HTTPS upgrade example (requires a custom domain + validated ACM cert):
#
# resource "aws_lb_listener" "https" {
#   load_balancer_arn = aws_lb.main[0].arn
#   port              = 443
#   protocol          = "HTTPS"
#   ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
#   certificate_arn   = var.acm_certificate_arn
#
#   default_action {
#     type             = "forward"
#     target_group_arn = aws_lb_target_group.starter[0].arn
#   }
# }

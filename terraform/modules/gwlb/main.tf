data "aws_region" "current" {}

locals {
  # The ASG name is a plain string (not a reference) because the ENI manager
  # Lambda and its EventBridge rule must exist before the ASG launches its
  # first instance, while the rule's event pattern matches on the ASG name.
  # Referencing the ASG from the rule would create a dependency cycle.
  asg_name = "${var.name}-asg"
}

# ---------------------------------------------------------------------------
# Security groups
# ---------------------------------------------------------------------------
resource "aws_security_group" "geneve" {
  name_prefix = "${var.name}-geneve-"
  description = "Metaphor Gateway - GENEVE interface (GWLB-facing)"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name}-geneve-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "geneve" {
  security_group_id = aws_security_group.geneve.id
  description       = "GENEVE from GWLB"
  ip_protocol       = "udp"
  from_port         = 6081
  to_port           = 6081
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_ingress_rule" "health_check" {
  security_group_id = aws_security_group.geneve.id
  description       = "Health checks from GWLB"
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
  cidr_ipv4         = var.vpc_cidr
}

# Gossip replicates GWLB flow cookies between fleet peers so a replacement
# instance can take over mid-life flows. Peers talk directly to each other,
# hence the self-referencing rule.
resource "aws_vpc_security_group_ingress_rule" "gossip" {
  security_group_id            = aws_security_group.geneve.id
  description                  = "Gossip state sync between gateway peers"
  ip_protocol                  = "udp"
  from_port                    = 7470
  to_port                      = 7470
  referenced_security_group_id = aws_security_group.geneve.id
}

# The primary ENI has no internet path by design; NATed traffic egresses
# via the public ENI the ENI manager attaches at device index 1.
resource "aws_vpc_security_group_egress_rule" "geneve_vpc_out" {
  security_group_id = aws_security_group.geneve.id
  description       = "VPC internal traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_security_group" "public_eni" {
  name_prefix = "${var.name}-public-"
  description = "Metaphor Gateway - Public ENI (internet-facing)"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name}-public-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "public_internet_out" {
  security_group_id = aws_security_group.public_eni.id
  description       = "Internet egress for NAT traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------------------
# Gateway Load Balancer, target group, listener
# ---------------------------------------------------------------------------
resource "aws_lb" "this" {
  name               = "${var.name}-gwlb"
  load_balancer_type = "gateway"
  subnets            = var.endpoint_subnet_ids

  # AZ-isolated routing: traffic entering an endpoint in AZ-X only reaches
  # targets in AZ-X. Aligns with per-AZ EIP egress, avoids cross-AZ data
  # transfer charges, and contains failure domains. Cross-AZ failover would
  # not transfer mid-flow state across AZ boundaries (gossip is AZ-scoped).
  enable_cross_zone_load_balancing = false

  tags = {
    Name = "${var.name}-gwlb"
  }

  lifecycle {
    precondition {
      condition     = length(var.private_route_table_ids) == length(var.endpoint_subnet_ids)
      error_message = "private_route_table_ids must have the same length as endpoint_subnet_ids (paired by index)."
    }
    precondition {
      condition     = length(var.public_subnet_ids) == length(var.endpoint_subnet_ids)
      error_message = "public_subnet_ids must have the same length as endpoint_subnet_ids (one per AZ)."
    }
    precondition {
      condition     = length(var.eip_allocation_ids) == var.eips_per_az * length(var.public_subnet_ids)
      error_message = "eip_allocation_ids length must equal eips_per_az * number of public subnets (empty when eips_per_az is 0)."
    }
  }
}

resource "aws_lb_target_group" "this" {
  name        = "${var.name}-tg"
  port        = 6081
  protocol    = "GENEVE"
  target_type = "instance"
  vpc_id      = var.vpc_id

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "8080"
    path                = "/health"
    interval            = 10
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  # Keep flows pinned to the same target through drain (the AWS default, but
  # explicit so regressions are caught in review). The gateway's flow-cookie
  # state is per-instance, so rebalancing a mid-flow connection to a
  # different target would break the GENEVE return path.
  target_failover {
    on_deregistration = "no_rebalance"
    on_unhealthy      = "no_rebalance"
  }

  # Maximum drain window: existing flows get up to 350s to finish before the
  # deregistering target is removed.
  deregistration_delay = 350

  tags = {
    Name = "${var.name}-tg"
  }
}

resource "aws_lb_listener" "this" {
  load_balancer_arn = aws_lb.this.arn

  # Gateway listeners have no port or protocol; everything forwards.
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}

# ---------------------------------------------------------------------------
# GWLB endpoint service, one endpoint per AZ, private default routes
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint_service" "this" {
  acceptance_required        = false
  gateway_load_balancer_arns = [aws_lb.this.arn]
}

resource "aws_vpc_endpoint" "gwlb" {
  count = length(var.endpoint_subnet_ids)

  vpc_id            = var.vpc_id
  service_name      = aws_vpc_endpoint_service.this.service_name
  vpc_endpoint_type = "GatewayLoadBalancer"
  subnet_ids        = [var.endpoint_subnet_ids[count.index]]

  tags = {
    Name = "${var.name}-gwlbe-${count.index}"
  }
}

resource "aws_route" "private" {
  count = length(var.private_route_table_ids)

  route_table_id         = var.private_route_table_ids[count.index]
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = aws_vpc_endpoint.gwlb[count.index].id
}

# ---------------------------------------------------------------------------
# Gossip HMAC secret. Generated once and stored as a SecureString; instances
# fetch it at boot via FLOW_GOSSIP_SECRET_SOURCE and refresh periodically.
# ---------------------------------------------------------------------------
resource "random_bytes" "gossip_hmac" {
  length = 32
}

resource "aws_ssm_parameter" "gossip_hmac" {
  name  = "/flow/${var.name}/gossip-hmac"
  type  = "SecureString"
  value = random_bytes.gossip_hmac.base64

  tags = {
    Name = "${var.name}-gossip-hmac"
  }
}

# ---------------------------------------------------------------------------
# Instance IAM: only what gossip needs. Core NAT forwarding requires no AWS
# API access at all.
# ---------------------------------------------------------------------------
resource "aws_iam_role" "instance" {
  name_prefix = "${var.name}-gw-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "gossip" {
  name = "FlowGossip"
  role = aws_iam_role.instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # The shared HMAC key (initial load + periodic refresh).
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = aws_ssm_parameter.gossip_hmac.arn
      },
      {
        # SecureString decryption with the default SSM key, constrained so
        # the role cannot decrypt anything outside the SSM service path.
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "ssm.${data.aws_region.current.name}.amazonaws.com"
          }
        }
      },
      {
        # Peer discovery: instances find ASG siblings by tag.
        Effect   = "Allow"
        Action   = "ec2:DescribeInstances"
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "instance" {
  name_prefix = "${var.name}-gw-"
  role        = aws_iam_role.instance.name
}

# ---------------------------------------------------------------------------
# Launch template
# ---------------------------------------------------------------------------
# AMI resolution from the public AWS Marketplace SSM parameter. Tradeoff vs
# the CloudFormation template (which uses an EC2 launch-time resolve:ssm
# string): Terraform resolves this at plan time, so 'latest' is pinned to
# whatever was newest at the last apply. Re-run apply to roll the fleet onto
# a newer release; pinning gateway_version gives reproducible rollouts.
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/marketplace/prod-34beghzp66pd4/${var.gateway_version}"
}

resource "aws_launch_template" "this" {
  name_prefix = "${var.name}-lt-"

  # The SSM parameter data source marks its value sensitive; the AMI ID is
  # public, so unwrap it to keep plan output readable.
  image_id      = nonsensitive(data.aws_ssm_parameter.ami.value)
  instance_type = var.instance_type

  iam_instance_profile {
    arn = aws_iam_instance_profile.instance.arn
  }

  # Only the GENEVE SG here: the public ENI (with its own SG) is attached
  # later by the ENI manager at device index 1.
  vpc_security_group_ids = [aws_security_group.geneve.id]

  metadata_options {
    http_endpoint = "enabled"
    # IMDSv2 only. Hop limit 2 lets processes inside the gateway's network
    # namespaces still reach IMDS.
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.name}-nat"
    }
  }

  # The AMI writes user data verbatim to /etc/flowd/environment (env-file
  # format). GENEVE VNI, the GWLB endpoint and the GENEVE interface are
  # auto-detected at boot. Note the ssm:// scheme plus the absolute
  # parameter path yields a triple slash.
  user_data = base64encode(<<-EOT
    GENEVE_ENABLED=true
    GENEVE_PORT=6081
    FLOW_GOSSIP_ENABLED=true
    FLOW_GOSSIP_SECRET_SOURCE=ssm://${aws_ssm_parameter.gossip_hmac.name}
  EOT
  )
}

# ---------------------------------------------------------------------------
# Auto Scaling group
# ---------------------------------------------------------------------------
resource "aws_autoscaling_group" "this" {
  name = local.asg_name

  min_size         = var.min_size
  max_size         = var.max_size
  desired_capacity = var.desired_capacity

  vpc_zone_identifier = var.endpoint_subnet_ids
  target_group_arns   = [aws_lb_target_group.this.arn]

  # GWLB target health (HTTP 8080 /health) drives instance health. 600s
  # grace covers public ENI attach + gateway boot + the health threshold.
  health_check_type         = "ELB"
  health_check_grace_period = 600

  launch_template {
    id      = aws_launch_template.this.id
    version = aws_launch_template.this.latest_version
  }

  # Hooks are declared inline so they exist before the very first instance
  # launches. ABANDON on launch discards any instance the ENI manager never
  # finished (no public ENI means no internet path). CONTINUE on terminate
  # lets termination proceed even if cleanup fails.
  initial_lifecycle_hook {
    name                 = "${var.name}-launch-hook"
    lifecycle_transition = "autoscaling:EC2_INSTANCE_LAUNCHING"
    heartbeat_timeout    = 300
    default_result       = "ABANDON"
  }

  initial_lifecycle_hook {
    name                 = "${var.name}-terminate-hook"
    lifecycle_transition = "autoscaling:EC2_INSTANCE_TERMINATING"
    heartbeat_timeout    = 300
    default_result       = "CONTINUE"
  }

  # Launch-before-terminate so capacity never dips while launch template
  # changes (new AMI, instance type) roll through the fleet one batch at a
  # time. Warmup matches the time for the ENI manager + target health.
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 100
      max_healthy_percentage = 200
      instance_warmup        = 120
    }
  }

  tag {
    key                 = "Name"
    value               = "${var.name}-nat"
    propagate_at_launch = false
  }

  # Ordering that matters:
  # - aws_route.private: private routing through the GWLB endpoints must
  #   exist before instances come up.
  # - Event rule + target + permission: if any of the EventBridge wiring is
  #   not in place when the first instance launches, the launch hook fires
  #   with no listener and ABANDON discards every instance after 300s, so
  #   the deploy never converges. This also forces destroy ordering: the
  #   ASG (and its terminate hooks) drains before the ENI manager goes away.
  depends_on = [
    aws_route.private,
    aws_cloudwatch_event_rule.eni_lifecycle,
    aws_cloudwatch_event_target.eni_manager,
    aws_lambda_permission.eni_manager,
  ]
}

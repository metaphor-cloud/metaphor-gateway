# AMI resolution from the public AWS Marketplace SSM parameter. Terraform
# resolves this at plan time, so 'latest' is pinned to whatever was newest at
# the last apply. Re-run apply to pick up a newer release, or pin
# gateway_version to a published version for reproducible rollouts.
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/marketplace/prod-34beghzp66pd4/${var.gateway_version}"
}

data "aws_partition" "current" {}
data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  use_existing_eip = var.eip_allocation_id != null
  associate_eip    = var.create_eip || local.use_existing_eip

  # When a Cloudflare Connector token parameter is given, the instance reads it
  # from SSM at boot and egresses through the WARP tunnel.
  warp_enabled = var.warp_token_ssm_parameter != null

  # User data is the AMI's env file. Plain NAT mode keeps GENEVE off; the WARP
  # line is added only when a token parameter is configured.
  user_data = join("\n", concat(
    ["GENEVE_ENABLED=false"],
    local.warp_enabled ? ["WARP_TOKEN_SSM=${var.warp_token_ssm_parameter}"] : [],
    [""],
  ))
}

# ---------------------------------------------------------------------------
# Security group: the instance must accept any traffic it forwards for the
# VPC, so ingress is wide open to the VPC CIDR only. Egress is the NAT path.
# ---------------------------------------------------------------------------
resource "aws_security_group" "nat" {
  name_prefix = "${var.name}-nat-"
  description = "${var.name} - NAT instance"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name}-nat-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpc_in" {
  security_group_id = aws_security_group.nat.id
  description       = "All traffic from VPC (for NAT forwarding)"
  ip_protocol       = "-1"
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "internet_out" {
  security_group_id = aws_security_group.nat.id
  description       = "Internet egress for NAT traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------------------
# NAT instance
# ---------------------------------------------------------------------------
resource "aws_instance" "this" {
  # The SSM parameter data source marks its value sensitive; the AMI ID is
  # public, so unwrap it to keep plan output readable.
  ami                    = nonsensitive(data.aws_ssm_parameter.ami.value)
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [aws_security_group.nat.id]

  # Only attached when a WARP token parameter is set; plain NAT needs no IAM.
  iam_instance_profile = local.warp_enabled ? aws_iam_instance_profile.warp[0].name : null

  # Required for NAT: the instance forwards packets that are not addressed
  # to it, which source/dest checking would otherwise drop.
  source_dest_check = false

  metadata_options {
    http_endpoint = "enabled"
    # IMDSv2 only. Hop limit 2 lets processes inside the gateway's network
    # namespaces still reach IMDS.
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  # The AMI writes user data verbatim to /etc/flowd/environment (env-file
  # format). Interfaces are auto-detected at boot.
  user_data                   = local.user_data
  user_data_replace_on_change = true

  tags = {
    Name = "${var.name}-nat"
  }
}

# ---------------------------------------------------------------------------
# Cloudflare Connector (WARP) egress: instance role to read the token from SSM.
#
# The boot script runs `aws ssm get-parameter --with-decryption`, so the role
# needs ssm:GetParameter on the token parameter plus kms:Decrypt for the
# SecureString. kms:Decrypt is scoped to the SSM service, which covers the
# default SSM key (alias/aws/ssm); for a customer-managed key, allow that key
# ARN instead. Created only when warp_token_ssm_parameter is set.
# ---------------------------------------------------------------------------
resource "aws_iam_role" "warp" {
  count       = local.warp_enabled ? 1 : 0
  name_prefix = "${var.name}-warp-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "warp" {
  count = local.warp_enabled ? 1 : 0
  name  = "ReadWarpToken"
  role  = aws_iam_role.warp[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:parameter${var.warp_token_ssm_parameter}"
      },
      {
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "ssm.${data.aws_region.current.name}.amazonaws.com"
          }
        }
      },
    ]
  })
}

resource "aws_iam_instance_profile" "warp" {
  count       = local.warp_enabled ? 1 : 0
  name_prefix = "${var.name}-warp-"
  role        = aws_iam_role.warp[0].name
}

# ---------------------------------------------------------------------------
# Elastic IP: create a new one (default), or associate an existing
# allocation when eip_allocation_id is set.
# ---------------------------------------------------------------------------
resource "aws_eip" "this" {
  count = var.create_eip && !local.use_existing_eip ? 1 : 0

  domain = "vpc"

  tags = {
    Name = "${var.name}-nat-eip"
  }
}

resource "aws_eip_association" "this" {
  count = local.associate_eip ? 1 : 0

  allocation_id = local.use_existing_eip ? var.eip_allocation_id : aws_eip.this[0].id
  instance_id   = aws_instance.this.id
}

data "aws_eip" "existing" {
  count = local.use_existing_eip ? 1 : 0

  id = var.eip_allocation_id
}

# ---------------------------------------------------------------------------
# Default routes in the private route tables, via the instance's primary ENI
# ---------------------------------------------------------------------------
resource "aws_route" "private" {
  for_each = toset(var.private_route_table_ids)

  route_table_id         = each.value
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_instance.this.primary_network_interface_id
}

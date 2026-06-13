# AMI resolution from the public AWS Marketplace SSM parameter. Terraform
# resolves this at plan time, so 'latest' is pinned to whatever was newest at
# the last apply. Re-run apply to pick up a newer release, or pin
# gateway_version to a published version for reproducible rollouts.
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/marketplace/prod-34beghzp66pd4/${var.gateway_version}"
}

locals {
  use_existing_eip = var.eip_allocation_id != null
  associate_eip    = var.create_eip || local.use_existing_eip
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
  # format). Plain NAT mode needs nothing else: interfaces are auto-detected
  # at boot.
  user_data                   = <<-EOT
    GENEVE_ENABLED=false
  EOT
  user_data_replace_on_change = true

  tags = {
    Name = "${var.name}-nat"
  }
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

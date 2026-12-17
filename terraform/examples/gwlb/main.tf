# A VPC across az_count Availability Zones, each with a public and a private
# subnet, and a Metaphor Gateway fleet behind a Gateway Load Balancer as the
# private subnets' way out. Applies with no input.

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = var.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = var.name }
}

resource "aws_subnet" "public" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  availability_zone = local.azs[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index)
  tags              = { Name = "${var.name}-public-${local.azs[count.index]}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-public" }

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }
}

resource "aws_route_table_association" "public" {
  count          = var.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private subnets hold the workloads, the load balancer and its endpoints.
resource "aws_subnet" "private" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  availability_zone = local.azs[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 10 + count.index)
  tags              = { Name = "${var.name}-private-${local.azs[count.index]}" }
}

# One route table per zone and no default route: the gateway's stack adds a
# route to that zone's own endpoint, which keeps traffic inside its zone.
resource "aws_route_table" "private" {
  count  = var.az_count
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-private-${local.azs[count.index]}" }

  lifecycle {
    ignore_changes = [route]
  }
}

resource "aws_route_table_association" "private" {
  count          = var.az_count
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

module "gateway" {
  source = "../../modules/gwlb"

  name                        = var.name
  vpc_id                      = aws_vpc.this.id
  public_subnet_ids           = aws_subnet.public[*].id
  endpoint_subnet_ids         = aws_subnet.private[*].id
  private_route_table_ids     = aws_route_table.private[*].id
  desired_capacity            = var.az_count
  min_size                    = var.az_count
  max_size                    = var.az_count + 1
  instance_type               = var.instance_type
  gateway_version             = var.gateway_version
  warp_token_parameter_prefix = var.warp_token_parameter_prefix

  depends_on = [aws_route_table_association.public, aws_route_table_association.private]
}

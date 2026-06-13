terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# One independent NAT instance per AZ. Each AZ's private route table points
# at its own instance, so traffic stays zonal and an AZ outage only affects
# that AZ. There is no automatic failover between instances; for
# health-checked replacement use the gwlb example instead.
module "nat" {
  source   = "../../modules/instance"
  for_each = var.availability_zones

  name                    = "${var.name}-${each.key}"
  vpc_id                  = var.vpc_id
  vpc_cidr                = var.vpc_cidr
  public_subnet_id        = each.value.public_subnet_id
  private_route_table_ids = [each.value.private_route_table_id]
  gateway_version         = var.gateway_version
  instance_type           = var.instance_type
}

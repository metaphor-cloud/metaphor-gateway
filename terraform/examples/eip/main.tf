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

module "nat" {
  source = "../../modules/instance"

  name                    = var.name
  vpc_id                  = var.vpc_id
  vpc_cidr                = var.vpc_cidr
  public_subnet_id        = var.public_subnet_id
  private_route_table_ids = var.private_route_table_ids

  # Style 1 (default): the module allocates a fresh Elastic IP and
  # associates it with the instance.
  create_eip = true

  # Style 2: bring your own allocation. Uncomment to associate an existing
  # EIP instead of creating one (takes precedence over create_eip), useful
  # when the egress IP is allowlisted by downstream services.
  # eip_allocation_id = "eipalloc-0123456789abcdef0"
  eip_allocation_id = var.eip_allocation_id
}

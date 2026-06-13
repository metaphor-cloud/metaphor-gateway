variable "name" {
  description = "Name prefix for all resources created by this module. Keep it short: it is embedded in load balancer and target group names."
  type        = string

  validation {
    condition     = length(var.name) <= 24 && can(regex("^[a-zA-Z][a-zA-Z0-9-]*$", var.name))
    error_message = "name must start with a letter, contain only alphanumerics and hyphens, and be at most 24 characters."
  }
}

variable "vpc_id" {
  description = "VPC where Metaphor Gateway is deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC. Used for security group rules."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block, e.g. 10.0.0.0/16."
  }
}

variable "endpoint_subnet_ids" {
  description = "Subnets for the GWLB endpoints, one per AZ (typically private subnets). The GWLB and the NAT instances also live here (two-tier architecture)."
  type        = list(string)
}

variable "private_route_table_ids" {
  description = "Route table IDs of private subnets, paired by index with endpoint_subnet_ids. Each gets a 0.0.0.0/0 route to its AZ's GWLB endpoint."
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Public subnets with internet gateway routes, one per AZ, paired by index with endpoint_subnet_ids. The ENI manager attaches each instance's public ENI here."
  type        = list(string)
}

variable "eip_allocation_ids" {
  description = "Pre-allocated Elastic IP allocation IDs. Length must be eips_per_az * number of public subnets. Order matters: the first eips_per_az allocations are the pool for the first public subnet, the next eips_per_az for the second, etc."
  type        = list(string)
  default     = []
}

variable "eips_per_az" {
  description = "Pre-allocated EIPs per AZ. 0 = ephemeral (fresh EIP per instance, nothing to allowlist). 1 = one stable IP per AZ with a brief flap during instance refresh. 2+ = blue/green pool; the egress IP set is exactly the configured pool (use at least 2 for desired_capacity 1 per AZ)."
  type        = number
  default     = 0

  validation {
    condition     = var.eips_per_az >= 0 && floor(var.eips_per_az) == var.eips_per_az
    error_message = "eips_per_az must be a non-negative integer."
  }
}

variable "gateway_version" {
  description = "Metaphor Gateway version. Use 'latest' for the newest published AMI or pin a published version (e.g. 1.4.0)."
  type        = string
  default     = "latest"

  validation {
    condition     = can(regex("^(latest|[0-9A-Za-z][0-9A-Za-z._-]*)$", var.gateway_version))
    error_message = "gateway_version must be 'latest' or a published version label."
  }
}

variable "instance_type" {
  description = "EC2 instance type for NAT instances (ARM64/Graviton). t4g.small handles most workloads."
  type        = string
  default     = "t4g.small"

  validation {
    condition = contains([
      "t4g.nano", "t4g.micro", "t4g.small", "t4g.medium", "t4g.large",
      "c6g.medium", "c6g.large", "c6g.xlarge",
      "c7g.medium", "c7g.large", "c7g.xlarge",
    ], var.instance_type)
    error_message = "instance_type must be one of the supported ARM64/Graviton types."
  }
}

variable "desired_capacity" {
  description = "Number of NAT instances to run."
  type        = number
  default     = 2

  validation {
    condition     = var.desired_capacity >= 1 && var.desired_capacity <= 10
    error_message = "desired_capacity must be between 1 and 10."
  }
}

variable "min_size" {
  description = "Minimum number of NAT instances."
  type        = number
  default     = 1

  validation {
    condition     = var.min_size >= 1 && var.min_size <= 10
    error_message = "min_size must be between 1 and 10."
  }
}

variable "max_size" {
  description = "Maximum number of NAT instances."
  type        = number
  default     = 3

  validation {
    condition     = var.max_size >= 1 && var.max_size <= 10
    error_message = "max_size must be between 1 and 10."
  }
}

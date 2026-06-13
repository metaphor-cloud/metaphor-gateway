variable "region" {
  description = "AWS region to deploy into."
  type        = string
}

variable "name" {
  description = "Name prefix for all resources (max 24 characters)."
  type        = string
  default     = "metaphor-gw"
}

variable "vpc_id" {
  description = "VPC where Metaphor Gateway is deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "endpoint_subnet_ids" {
  description = "Subnets for the GWLB endpoints and NAT instances, one per AZ."
  type        = list(string)
}

variable "private_route_table_ids" {
  description = "Private route tables, paired by index with endpoint_subnet_ids."
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Public subnets for NAT egress, one per AZ, paired by index with endpoint_subnet_ids."
  type        = list(string)
}

variable "eips_per_az" {
  description = "Pre-allocated EIPs per AZ (0 = ephemeral, 1 = stable with flap, 2+ = blue/green pool)."
  type        = number
  default     = 0
}

variable "eip_allocation_ids" {
  description = "Existing EIP allocation IDs, eips_per_az per public subnet, in subnet order."
  type        = list(string)
  default     = []
}

variable "gateway_version" {
  description = "Metaphor Gateway version ('latest' or a published version)."
  type        = string
  default     = "latest"
}

variable "instance_type" {
  description = "ARM64/Graviton instance type."
  type        = string
  default     = "t4g.small"
}

variable "min_size" {
  description = "Minimum number of NAT instances."
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum number of NAT instances."
  type        = number
  default     = 3
}

variable "desired_capacity" {
  description = "Number of NAT instances to run."
  type        = number
  default     = 2
}

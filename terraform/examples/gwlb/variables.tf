variable "region" {
  description = "Region to deploy in. null uses the AWS CLI's configured region."
  type        = string
  default     = null
}

variable "name" {
  description = "Name for the stack and the VPC."
  type        = string
  default     = "metaphor-gwlb"
}

variable "vpc_cidr" {
  description = "CIDR of the VPC this example creates."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Availability Zones to span, each with its own gateway and egress address."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 1 && var.az_count <= 6
    error_message = "az_count must be between 1 and 6."
  }
}

variable "instance_type" {
  description = "Graviton instance type for each gateway."
  type        = string
  default     = "t4g.small"
}

variable "gateway_version" {
  description = "latest, stable, or a published version."
  type        = string
  default     = "latest"
}

variable "warp_token_parameter_prefix" {
  description = "SSM prefix holding one Cloudflare connector token per Availability Zone. Empty runs without Cloudflare."
  type        = string
  default     = ""
}

variable "create_test_workload" {
  description = "Launch a t4g.nano in each private subnet, reachable through Systems Manager, to see egress work."
  type        = bool
  default     = false
}

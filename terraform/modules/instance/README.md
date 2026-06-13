# Metaphor Gateway: NAT instance module

Deploys a single Metaphor Gateway NAT instance in a public subnet and points
any number of private route tables at it. This is the simple, single-AZ
deployment: one eBPF NAT instance, no load balancer. For multi-AZ high
availability with health-checked instance replacement, use the `gwlb` module
instead.

What it creates:

- Security group: all traffic in from the VPC CIDR, all traffic out.
- EC2 instance from the Metaphor Gateway Marketplace AMI with source/dest
  check disabled and IMDSv2 required. No IAM instance profile: plain NAT
  needs no AWS API access.
- A `0.0.0.0/0` route in each private route table, via the instance's
  primary ENI.
- Optionally an Elastic IP (created by default), or an association of an
  existing allocation via `eip_allocation_id`.

## Usage

```hcl
module "nat" {
  source = "../../modules/instance"

  name                    = "metaphor-nat"
  vpc_id                  = "vpc-0123456789abcdef0"
  vpc_cidr                = "10.0.0.0/16"
  public_subnet_id        = "subnet-0123456789abcdef0"
  private_route_table_ids = ["rtb-0123456789abcdef0"]
}
```

## Variables

`name`, `vpc_id`, `vpc_cidr`, `public_subnet_id` and
`private_route_table_ids` are required. Optional: `gateway_version`
(default `latest`, pin to a published version such as `1.4.0` for
reproducible rollouts), `instance_type` (default `t4g.small`, ARM64/Graviton
only), `create_eip` (default `true`) and `eip_allocation_id` (bring an
existing EIP; takes precedence over `create_eip`).

Note on `latest`: Terraform resolves the Marketplace SSM parameter at plan
time, so `latest` is pinned to the newest AMI at your most recent apply.
Re-run `terraform apply` to pick up new releases.

## Outputs

`instance_id`, `primary_network_interface_id`, `private_ip`, `public_ip`.

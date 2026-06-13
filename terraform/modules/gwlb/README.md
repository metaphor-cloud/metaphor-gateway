# Metaphor Gateway: GWLB fleet module

Deploys a highly available Metaphor Gateway NAT fleet behind a Gateway Load
Balancer across one or more availability zones (two-tier architecture: the
GWLB, its endpoints and the NAT instances share the endpoint subnets).

What it creates:

- Gateway Load Balancer (cross-zone disabled for AZ-isolated routing), a
  GENEVE target group (port 6081, HTTP health check on 8080 `/health`,
  no-rebalance failover, 350s deregistration delay), listener, endpoint
  service, one GWLB endpoint per AZ, and a `0.0.0.0/0` route per private
  route table.
- Security groups: a GENEVE SG (UDP 6081 + TCP 8080 from the VPC, UDP 7470
  gossip from itself, egress restricted to the VPC) and a public ENI SG
  (egress only).
- A gossip HMAC key as an SSM SecureString plus the minimal instance role
  that gossip needs (read the parameter, decrypt via SSM, discover peers).
- Launch template (Marketplace AMI, IMDSv2 required, GENEVE + gossip user
  data) and an Auto Scaling group with ELB health checks, lifecycle hooks
  and rolling instance refresh.
- The ENI manager Lambda (`lambda/eni_manager.py`) plus EventBridge wiring.
  It attaches a public ENI and EIP to every instance at launch and cleans up
  at terminate. Dual-ENI is required: the instances sit behind the GWLB
  route themselves, so without a dedicated public ENI a fresh instance
  could never pass health checks (egress deadlock).

## Usage

```hcl
module "gateway" {
  source = "../../modules/gwlb"

  name     = "metaphor-gw"
  vpc_id   = "vpc-0123456789abcdef0"
  vpc_cidr = "10.0.0.0/16"

  # Paired by index, one entry per AZ.
  endpoint_subnet_ids     = ["subnet-aaa", "subnet-bbb"]
  private_route_table_ids = ["rtb-aaa", "rtb-bbb"]
  public_subnet_ids       = ["subnet-ccc", "subnet-ddd"]

  # Egress IP contract (see variable docs): 0 = ephemeral, 1 = stable with
  # a brief flap during refresh, 2+ = strict allowlistable pool.
  eips_per_az        = 0
  eip_allocation_ids = []
}
```

## Variables

Required: `name` (short prefix, max 24 chars), `vpc_id`, `vpc_cidr`,
`endpoint_subnet_ids`, `private_route_table_ids`, `public_subnet_ids` (all
three lists paired by index, one entry per AZ). Optional: `eips_per_az`
(default 0) with `eip_allocation_ids` (length must be
`eips_per_az * number of public subnets`, pools ordered per subnet),
`gateway_version` (default `latest`), `instance_type` (default `t4g.small`),
`min_size`/`max_size`/`desired_capacity` (defaults 1/3/2).

Note on `latest`: Terraform resolves the Marketplace AMI parameter at plan
time, so `latest` is pinned to the newest AMI at your most recent apply.
Re-running `terraform apply` updates the launch template and the instance
refresh rolls the fleet.

Note on destroy: `terraform destroy` drains the ASG first, so the terminate
lifecycle hook cleans up the Lambda-managed public ENIs and auto-allocated
EIPs. If the hook ever fails, look for leftovers tagged
`metaphor:managed=true` / `metaphor:stack-name=<name>`.

## Outputs

`gwlb_arn`, `endpoint_service_name`, `target_group_arn`, `asg_name`,
`endpoint_ids`.

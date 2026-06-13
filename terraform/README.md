# Metaphor Gateway Terraform examples

Reusable modules and runnable examples for deploying the Metaphor Gateway
eBPF NAT AMI from the AWS Marketplace.

Modules:

- `modules/instance`: a single NAT instance in a public subnet routing any
  number of private route tables. Simple, single-AZ.
- `modules/gwlb`: a highly available fleet behind a Gateway Load Balancer
  with health-checked instance replacement, per-AZ endpoints, dual-ENI
  egress and gossip flow-state sync.

Examples (each is a standalone root configuration):

- `examples/single-instance`: the minimal deployment.
- `examples/multi-az`: one independent instance per AZ.
- `examples/eip`: single instance showing both Elastic IP styles
  (create new vs bring your own allocation).
- `examples/gwlb`: the HA fleet across two or more AZs.

All modules require Terraform >= 1.5 and the AWS provider ~> 5.0. The AMI
is resolved from the public Marketplace SSM parameter
`/aws/service/marketplace/prod-34beghzp66pd4/<version>`; you must be
subscribed to Metaphor Gateway in AWS Marketplace for instances to launch.

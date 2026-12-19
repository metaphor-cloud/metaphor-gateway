# Metaphor Gateway

Metaphor Gateway is a NAT gateway for AWS that runs on EC2 instances in your own
account. It is sold as an AMI on AWS Marketplace. NAT happens in eBPF, there is
no per-gigabyte processing charge, and every connection is visible in a
dashboard.

This repository holds what you need to deploy it outside the Marketplace
console: the CloudFormation templates of the current release, and Terraform
modules and examples that deploy the same templates.

```
cloudformation/
  nat-metaphor-gateway.yml        One gateway, no load balancer
  gwlb-metaphor-gateway.yml       A fleet behind a Gateway Load Balancer
  nat-metaphor-gateway-sar.yml    The same two, with their Lambda functions taken from the
  gwlb-metaphor-gateway-sar.yml   metaphor-gateway-manager serverless application
terraform/
  modules/nat      modules/gwlb       Deploy a template as a stack
  examples/nat     examples/gwlb      Build a VPC and a gateway in it
```

The templates are generated from each release and are the ones Marketplace
buyers receive. The first line of each names its release. Do not edit them: send
changes through an issue.

## Before you start

Subscribe to [Metaphor Gateway on AWS Marketplace](https://aws.amazon.com/marketplace/search/results?searchTerms=Metaphor+Gateway).
The subscription is what lets your account launch the AMI. Without it the stack
fails when it first launches an instance.

## Which one

| You want | Use |
|---|---|
| One stable egress address, smallest cost, a short gap when the gateway is replaced | `nat` |
| No single point of failure, a gateway and an egress address in every Availability Zone | `gwlb` |

**NAT.** One gateway in an Auto Scaling group of one. Your private route tables
and the Elastic IP point at a network interface that belongs to the stack, not
to the instance. When the instance is replaced, for a failure or an update, the
interface moves to the new one. Routes and the egress address never change.
Expect egress to stop for under a minute during a replacement.

**Gateway Load Balancer.** An Auto Scaling group of gateways behind a Gateway
Load Balancer, with an endpoint in each Availability Zone. A zone's traffic
stays in its zone, so each zone needs at least one gateway. Updates replace the
fleet by rolling instance refresh.

## Terraform

Each example builds its own VPC and applies with no input.

```sh
cd terraform/examples/nat        # or terraform/examples/gwlb
terraform init
terraform apply
```

To watch it work, add a small instance in the private subnet that can only
reach Systems Manager through the gateway:

```sh
terraform apply -var create_test_workload=true
terraform output test_command    # run it: it prints the workload's egress address
```

To use a module in your own VPC:

```hcl
module "gateway" {
  source = "github.com/metaphor-cloud/metaphor-gateway//terraform/modules/nat"

  name                    = "egress"
  vpc_id                  = aws_vpc.main.id
  public_subnet_id        = aws_subnet.public.id
  private_route_table_ids = [aws_route_table.private.id]
}
```

The private route tables must have no `0.0.0.0/0` route: the stack adds it. The
modules create a CloudFormation stack, and a small S3 bucket that holds the
template, because CloudFormation takes a template of this size only from S3.
Every template parameter is a module variable. OpenTofu works the same way.

## CloudFormation

The templates are too large to pass inline, so upload one first:

```sh
aws s3 cp cloudformation/nat-metaphor-gateway.yml s3://YOUR_BUCKET/

aws cloudformation create-stack \
  --stack-name egress \
  --template-url https://YOUR_BUCKET.s3.amazonaws.com/nat-metaphor-gateway.yml \
  --capabilities CAPABILITY_IAM \
  --parameters \
      ParameterKey=VpcId,ParameterValue=vpc-0123456789abcdef0 \
      ParameterKey=PublicSubnetId,ParameterValue=subnet-0123456789abcdef0 \
      ParameterKey=PrivateRouteTable1,ParameterValue=rtb-0123456789abcdef0
```

The `-sar` templates deploy the same gateway with its Lambda functions coming
from the published [metaphor-gateway-manager](https://github.com/metaphor-cloud/metaphor-gateway-manager)
application. Use them when you fold the gateway into your own templates. They
also need `CAPABILITY_AUTO_EXPAND`.

## Egress addresses

The NAT template always uses one Elastic IP. Give it an existing allocation with
`EipAllocationId`, or leave that empty and it allocates one.

The load balancer template takes `EipsPerAz`:

- `1`: one stable address per zone. During an update the replacement uses a
  temporary address for a minute or two, then takes over the stable one.
- `2` or more: a fixed pool per zone. Gateways only ever use addresses from the
  pool, so the pool is exactly what a third party must allow.
- `0`: no Elastic IPs. Gateways use auto-assigned public addresses, which change
  on every replacement. The public subnets must assign public addresses on launch.

## Versions and updates

`GatewayVersion` chooses the AMI:

- `latest`: the newest published release.
- `stable`: the newest release that stayed the latest for two days.
- a version such as `1.0.19`: that release, until you change it.

With `latest` or `stable`, the stack checks for a newer AMI on a schedule
(`UpdateCheckSchedule`, daily by default) and replaces the gateways by instance
refresh. Set `AutoUpdateEnabled` to `false` to update only when you choose. Set
`UpdateNotificationEmail` to hear about each replacement.

## The dashboard

Each gateway reports to the Metaphor dashboard: fleet health, egress and cost by
workload, connection history and events. Connection receipts stay on the
gateway, and the dashboard reads them on demand. `ShipConnectionReceipts` copies
failed connections, or all of them, to the dashboard as well.

Gateway metrics and logs also go to CloudWatch in your account unless
`EnableCloudWatch` is `false`.

## Cloudflare

A gateway can register as a Cloudflare WARP connector. Egress then leaves
through Cloudflare, and Zero Trust clients can reach the subnets the connector
advertises. Traffic to AWS services in the gateway's region still goes direct.

1. In your Cloudflare account, create one high-availability WARP connector for
   each Availability Zone and give it that zone's subnets as routes. A connector
   that is not high-availability accepts one registration, and a replacement
   gateway cannot take its place.
2. Store each connector's token as an SSM SecureString named
   `<prefix>/<availability zone>`, for example `/egress/cloudflare/us-east-1a`.
3. Pass the prefix as `WarpTokenParameterPrefix` (`warp_token_parameter_prefix`).

A zone with no token runs as plain NAT. Do not use a `t4g.nano` with Cloudflare:
the template refuses it, because the client does not fit in its memory.

## Notes

- **Instance types.** Graviton only: `t4g.nano` to `t4g.large`; `c6g`, `c7g`,
  `c6gn` and `c7gn` from `medium` to `16xlarge`; `c8g` and `c8gn` from `medium`
  to `48xlarge`. EC2 does not offer every family in every region. The default
  is `t4g.small`.
- **Shell access.** There is no SSH, and the Systems Manager agent is off. Set
  `EnableSsmAgent` to `true` to allow Session Manager, which gives a root shell
  to anyone in the account who may start a session.
- **Connection limits.** One source address may hold 4,096 connections by
  default (`MaxConnectionsPerSource`). The connection table is sized from
  instance memory (`MaxConnections`).
- **Security tooling.** The gateway can ship connection records, events and
  logs to a Splunk-compatible HTTP Event Collector or a syslog collector, and can
  install the Huntress agent. See the `Siem` and `Huntress` parameters.
- **IPv4 only.** Do not route IPv6 through the gateway.

## Support

The product is licensed through your AWS Marketplace subscription. For product
support use the contact on the listing. For a problem with these templates or
modules, open an issue here.

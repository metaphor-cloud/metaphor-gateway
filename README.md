# Metaphor Gateway deployment examples

Metaphor Gateway is an EC2-based NAT gateway appliance for AWS, delivered as an AMI on the AWS Marketplace. The datapath is an eBPF program (the `flowd` daemon, written in Rust) that performs SNAT/DNAT for TCP, UDP, and ICMP in the kernel TC layer, without netfilter NAT or conntrack. You launch it from the Marketplace AMI, configure it with plain key=value user data, and route private subnets through it. There are no agents to install and no configuration management to run on the instance.

This repository contains CloudFormation templates and Terraform modules for the common deployment patterns:

```
cloudformation/
  single-instance.yml   One NAT instance, optional EIP, routes for any number of private route tables
  multi-az.yml          One NAT instance per AZ (any number), zonal routing, optional EIPs
  gwlb.yml              HA fleet behind a Gateway Load Balancer: ASG, GWLB endpoints,
                        per-AZ routes, EIP pool options
  cloudflare-warp.yml   Single NAT instance that egresses through a Cloudflare Connector (WARP) tunnel
terraform/
  modules/instance      Single NAT instance (optional Cloudflare WARP egress)
  modules/gwlb          GWLB fleet
  examples/             single-instance, multi-az, eip, gwlb, cloudflare-warp
```

## How it works

- **eBPF datapath.** NAT is implemented entirely in eBPF TC programs: address and port translation, checksum rewrite, TCP state tracking, and IP fragment handling happen per packet in the kernel. The appliance deliberately bypasses netfilter connection tracking for forwarded traffic, so there is no conntrack table to size or exhaust. iptables is present only for forwarding policy and routing marks; it performs no NAT.
- **Gateway Load Balancer integration.** The gateway acts as a GWLB target, decapsulating and re-encapsulating GENEVE (UDP 6081) with GWLB flow cookies preserved per connection, so return traffic follows the correct path. VNI and GWLB endpoint addresses are detected automatically.
- **Flow-state gossip.** Instances in the same AZ replicate GWLB flow-cookie state to each other over HMAC-authenticated UDP (port 7470 by default). When an instance is replaced during a rolling update, its successor already holds the flow cookies needed to keep return-path encapsulation working for flows the GWLB re-routes to it. Gossip preserves GWLB return-path continuity; it does not transfer NAT port mappings, so connections that were translated through a terminated instance still need to reconnect.
- **Health API.** Each instance serves HTTP `GET /health` on port 8080. This is a liveness probe: it returns 200 while `flowd` is running, and GWLB health checks fail when the process or instance is down, which triggers replacement by the Auto Scaling group.
- **Observability.** Each instance serves local health and gossip status endpoints on port 8080. The gateway can also publish NAT metrics to CloudWatch and stream live per-flow traffic data to a monitoring dashboard; both need IAM permissions and configuration that the templates in this repository intentionally leave out to stay minimal.
- **Version management.** Launch templates resolve the AMI through the AWS-managed SSM parameter path `/aws/service/marketplace/prod-34beghzp66pd4/latest` (or a pinned version such as `1.4.0`), so new instances pick up the published AMI without you tracking AMI IDs per region.

## Compared to AWS NAT Gateway

Reasons to use Metaphor Gateway:

- **Cost model.** AWS NAT Gateway bills per hour and per GB of data processed, per gateway. Metaphor Gateway is an EC2 instance: you pay the instance hourly rate and standard data transfer, with no per-GB processing charge. For workloads that move a lot of data through NAT, the per-GB charge usually dominates; check current AWS pricing for your region to compare.
- **Visibility.** AWS NAT Gateway exposes CloudWatch metrics and VPC Flow Logs, but no per-connection, real-time view. Metaphor Gateway provides connection-level NAT statistics, a queryable stats API on the instance, and a live traffic dashboard.
- **Control.** You choose the instance type and count, can pin or pool egress Elastic IPs, get OS access for inspection, and can optionally route egress through a Cloudflare WARP Connector tunnel.

Reasons to use AWS NAT Gateway instead, stated plainly:

- It is fully managed: no instances, AMI versions, or Auto Scaling groups to think about.
- It scales transparently with no capacity planning.
- Its operational surface is effectively zero. Metaphor Gateway reduces operations to template parameters and automated rolling updates, but you still own an ASG and an EC2 fleet.

## Compared to a self-managed NAT instance

- **Maintained AMI.** New versions are published to the Marketplace; the templates can pin a version or track `latest` and roll the fleet automatically. You do not maintain your own image pipeline or patch schedule for the NAT function.
- **eBPF instead of iptables MASQUERADE.** No netfilter NAT, no conntrack table tuning, no rule sets that grow over time. Port allocation, per-source connection limits, and idle timeouts are handled by the datapath, and port exhaustion drops packets safely and is surfaced as a counter rather than failing silently.
- **GWLB and health-checked failover built in.** A DIY NAT instance typically needs hand-rolled failover (route table swap scripts or ENI moves) that drops connections and takes seconds to minutes. The GWLB template gives you target health checks, multi-AZ deployment, and ASG-driven replacement.
- **Flow-state sync.** DIY NAT instances have no state replication, so any replacement abruptly breaks the GWLB return path for in-flight flows. Gossip keeps GWLB flow-cookie state alive across instance replacement so scale-in and rolling refreshes do not blackhole re-routed flows.
- **Plain configuration.** All boot-time configuration is key=value lines in EC2 user data; no SSH session or config management required.

## Getting started

1. Subscribe to Metaphor Gateway on the AWS Marketplace. Subscribing is what allows your account to launch the AMI and resolve the SSM parameter path.
2. Deploy one of the templates or Terraform examples.

CloudFormation, single instance:

```sh
aws cloudformation deploy \
  --template-file cloudformation/single-instance.yml \
  --stack-name metaphor-gateway \
  --parameter-overrides \
      VpcId=vpc-0123456789abcdef0 \
      VpcCidr=10.0.0.0/16 \
      PublicSubnetId=subnet-0123456789abcdef0 \
      PrivateRouteTableIds=rtb-0123456789abcdef0
```

The `gwlb.yml` template additionally needs `--capabilities CAPABILITY_IAM` for the instance role and the Lambda roles it creates; the single-instance and multi-az templates create no IAM resources.

See the Parameters section of each template for the full list, including instance type, gateway version, and EIP options.

Terraform, single instance:

```sh
cd terraform/examples/single-instance
terraform init
terraform apply
```

In both cases the AMI is resolved automatically from `/aws/service/marketplace/prod-34beghzp66pd4/latest`. Set the gateway version parameter to a published version label (for example `1.4.0`) to pin a specific release for reproducible rollouts.

## Choosing a deployment option

| Scenario | Use | Notes |
|---|---|---|
| Single AZ, dev/test, smallest footprint | `cloudformation/single-instance.yml` or `terraform/modules/instance` | One instance, one route. No HA: if the instance fails, egress stops until it is replaced. |
| Multi-AZ, cost-conscious | `cloudformation/multi-az.yml` | One instance per AZ with zonal routing, so each AZ keeps its own egress path and avoids cross-AZ data charges. No automatic instance replacement: a failed instance needs manual or external remediation. |
| Production HA | `cloudformation/gwlb.yml` or `terraform/modules/gwlb` | Auto Scaling group behind a Gateway Load Balancer with health-checked failover, per-AZ GWLB endpoints, and zero-downtime rolling updates via gossip. Adds the GWLB hourly and endpoint cost on top of the instances. |
| Egress through Cloudflare | `cloudformation/cloudflare-warp.yml` or `terraform/examples/cloudflare-warp` | Single instance that tunnels egress through a Cloudflare Connector (WARP). Token read from an SSM SecureString. See "Cloudflare WARP egress" below. |

The CloudFormation templates use the `AWS::LanguageExtensions` transform (`Fn::ForEach`) so they take lists rather than a fixed, numbered set of subnets. `single-instance.yml` accepts any number of route tables in `PrivateRouteTableIds`. The `multi-az.yml` and `gwlb.yml` templates take one entry per AZ across parallel lists: `AvailabilityZoneIndexes` (`0,1` for two AZs, `0,1,2` for three) drives the loop, and the subnet and route-table lists are read by position, so all three lists must be the same length. The Terraform modules take ordinary lists and need no index parameter.

In the GWLB deployment, cross-zone load balancing is disabled by design: traffic entering an endpoint in one AZ only reaches gateway instances in that AZ. This keeps egress IPs per-AZ, avoids cross-AZ data transfer charges, and contains failure domains.

## Elastic IP strategies

Egress IP behavior is a deployment choice:

- **Ephemeral.** Instances allocate an EIP at launch and release it at termination. Simplest option when no external party allowlists your egress IPs.
- **Stable.** The single-instance and multi-az templates can attach a specific EIP allocation you provide, so the egress IP survives instance replacement.

The GWLB template manages a per-AZ EIP pool through its `EipsPerAz` parameter:

- `0`: ephemeral. Every instance gets a fresh auto-allocated EIP; egress IPs change on every refresh.
- `1`: one stable IP per AZ. During a rolling replacement the new instance briefly uses a transient EIP (about 1-2 minutes) before the stable IP moves to it.
- `2` or more: a strict allowlist pool. You supply `EipsPerAz * number of AZs` allocation IDs; instances only ever use IPs from the pool, so the set of possible egress IPs is exactly what you allowlist. Size the pool to the peak instance count per AZ during a rolling refresh (typically 2).

## Cloudflare WARP egress

The gateway can route egress through a Cloudflare Connector (WARP) tunnel rather than straight to the internet gateway, so outbound traffic exits via Cloudflare's network. `cloudformation/cloudflare-warp.yml` and `terraform/examples/cloudflare-warp` show this for a single instance.

The Connector token is sensitive, so it is read at boot from an SSM SecureString parameter you create beforehand rather than embedded in the template:

```sh
aws ssm put-parameter --type SecureString \
  --name /metaphor-gateway/warp-token --value <connector-token>
```

You then pass that parameter's name to the deployment. The instance is given a minimal instance profile that can read and decrypt it (`ssm:GetParameter` plus `kms:Decrypt` scoped to the SSM service), reads the token at boot, and registers the Connector. RFC1918 and link-local ranges are excluded from the tunnel, so VPC, IMDS, and SSM management traffic stay local. A public subnet and public IP are still needed for the boot-time token fetch and to reach Cloudflare's edge before the tunnel is up.

For a Gateway Load Balancer fleet, Cloudflare supports a split-brain mode where GWLB health-check traffic returns to the load balancer (so auto scaling keeps working) while user traffic exits the tunnel. To use it, add the same `WARP_TOKEN_SSM` wiring and instance-role permission to `gwlb.yml`, plus `CLOUDFLARE_ENABLED=true` in the launch template user data.

## Requirements and notes

- **Instance types.** ARM64 (Graviton) only: t4g.nano through t4g.large, c6g and c7g medium through xlarge. The templates default to t4g.small.
- **IMDSv2.** The launch configurations enforce IMDSv2 (`HttpTokens: required`).
- **Source/destination check.** Must be disabled for a NAT instance; the templates handle this on the relevant ENIs.
- **Health API.** HTTP on port 8080, path `/health`, used by GWLB target group health checks. It also exposes `/gossip/peers` and, when an API secret is configured, authenticated NAT statistics endpoints under `/api/v1/`.
- **Shell access.** The single-instance and multi-az templates attach no instance profile; the GWLB template attaches a minimal gossip-only role and the Cloudflare template a token-read-only role. If you want SSM Session Manager access, add the `AmazonSSMManagedInstanceCore` managed policy to an instance profile (creating one for single-instance and multi-az, or extending the existing role for gwlb and cloudflare-warp); otherwise use an SSH key of your own.
- **Gossip.** UDP port 7470 between instances in the same AZ, authenticated with an HMAC key stored as an SSM SecureString. The GWLB template creates the key and security group rule for you.
- **IPv4 only.** The gateway performs IPv4 NAT. IPv6 traffic is not translated or monitored; do not route IPv6 through the appliance.
- **GENEVE.** Standard GENEVE on UDP 6081 with roughly 50-70 bytes of encapsulation overhead; account for this in MTU planning on the GWLB path.

## License and support

The product is licensed through your AWS Marketplace subscription; see the Marketplace listing for terms. For product support, use the support contact on the AWS Marketplace listing. For problems with the templates and modules in this repository, open a GitHub issue.

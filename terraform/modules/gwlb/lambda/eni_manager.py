# ENI Manager Lambda - unified EipsPerAz pool model.
#
# Attaches a public ENI + EIP to each NAT instance on launch (dual-ENI is
# required because single-ENI mode causes a health check deadlock with GWLB).
# Uses user-provided EIPs when available, otherwise allocates new ones.
# Cleans up ENIs and auto-allocated EIPs on terminate; user-provided EIPs
# are disassociated but not released.
#
# EIPS_PER_AZ controls the egress IP contract:
#   0   : pure ephemeral. Every instance auto-allocates a fresh EIP at
#         launch, released at terminate. No stable egress IPs.
#   1   : 1-slot pool per AZ. New instance during refresh allocates a
#         transient EIP (pool exhausted by old). When old terminates,
#         migrate_pool_on_terminate atomically moves the slot to the
#         successor and releases the transient. Egress IP briefly flaps
#         to the transient during refresh, returns to slot post-refresh.
#   >=2 : N-slot pool per AZ (blue/green). New instance claims the
#         currently-free slot. Old keeps its slot until terminate, then
#         releases back to pool. No transient EIPs allocated. Egress IP
#         is always one of the configured pool EIPs.
#
# USER_EIPS is the flat list from EIP_ALLOCATION_IDS, partitioned by
# PUBLIC_SUBNETS order: first EIPS_PER_AZ go to subnet 0, next EIPS_PER_AZ
# to subnet 1, etc.
import boto3, os, time

ec2 = boto3.client('ec2')
asg_client = boto3.client('autoscaling')
elb_client = boto3.client('elbv2')
PUB_SUBS = os.environ['PUBLIC_SUBNETS'].split(',')
PUB_SG = os.environ['PUBLIC_SECURITY_GROUP']
STACK = os.environ['STACK_NAME']
ASG_NAME = os.environ.get('ASG_NAME', f'{STACK}-asg')
EIPS_PER_AZ = int(os.environ.get('EIPS_PER_AZ', '0'))
_raw_eips = os.environ.get('EIP_ALLOCATION_IDS', '')
USER_EIPS = [e.strip() for e in _raw_eips.split(',') if e.strip()] if _raw_eips else []
AZ_MAP = None


def get_az_map():
    global AZ_MAP
    if AZ_MAP is None:
        subs = ec2.describe_subnets(SubnetIds=PUB_SUBS)['Subnets']
        subs_sorted = sorted(subs, key=lambda s: PUB_SUBS.index(s['SubnetId']))
        AZ_MAP = {}
        for i, s in enumerate(subs_sorted):
            start = i * EIPS_PER_AZ
            pool = USER_EIPS[start:start + EIPS_PER_AZ] if EIPS_PER_AZ > 0 else []
            AZ_MAP[s['AvailabilityZone']] = {'subnet': s['SubnetId'], 'pool': pool}
    return AZ_MAP


def make_tags(iid):
    return [
        {'Key': 'Name', 'Value': f'{STACK}-nat-public-{iid}'},
        {'Key': 'metaphor:managed', 'Value': 'true'},
        {'Key': 'metaphor:instance', 'Value': iid},
        {'Key': 'metaphor:stack-name', 'Value': STACK},
    ]


def create_and_attach_eni(iid, ps, tags):
    eni = ec2.create_network_interface(
        SubnetId=ps, Groups=[PUB_SG],
        Description=f'Metaphor Gateway public ENI - {iid}',
        TagSpecifications=[{'ResourceType': 'network-interface', 'Tags': tags}])
    ni = eni['NetworkInterface']['NetworkInterfaceId']
    ec2.modify_network_interface_attribute(NetworkInterfaceId=ni, SourceDestCheck={'Value': False})
    ec2.attach_network_interface(NetworkInterfaceId=ni, InstanceId=iid, DeviceIndex=1)
    for _ in range(30):
        st = ec2.describe_network_interfaces(NetworkInterfaceIds=[ni])['NetworkInterfaces'][0]
        if st.get('Attachment', {}).get('Status') == 'attached':
            break
        time.sleep(1)
    pri = ec2.describe_network_interfaces(Filters=[
        {'Name': 'attachment.instance-id', 'Values': [iid]},
        {'Name': 'attachment.device-index', 'Values': ['0']}])
    for p in pri['NetworkInterfaces']:
        ec2.modify_network_interface_attribute(
            NetworkInterfaceId=p['NetworkInterfaceId'], SourceDestCheck={'Value': False})
    return ni


def find_free_pool_eip(pool):
    """Return AllocationId of the first unassociated EIP in pool, else None."""
    if not pool:
        return None
    try:
        addrs = ec2.describe_addresses(AllocationIds=pool)['Addresses']
    except Exception as e:
        print(f'describe_addresses pool={pool} failed: {e}')
        return None
    for a in addrs:
        if not a.get('AssociationId'):
            return a['AllocationId']
    return None


def allocate_transient(iid, az):
    """Auto-allocated EIP; released when this instance terminates."""
    tags = make_tags(iid) + [
        {'Key': 'metaphor:auto-allocated', 'Value': 'true'},
        {'Key': 'metaphor:role', 'Value': 'transient'},
        {'Key': 'metaphor:az-slot', 'Value': az},
    ]
    eip = ec2.allocate_address(Domain='vpc',
                               TagSpecifications=[{'ResourceType': 'elastic-ip', 'Tags': tags}])
    print(f'Allocated transient EIP {eip["AllocationId"]} for {iid} in {az}')
    return eip['AllocationId']


def launch(iid):
    r = ec2.describe_instances(InstanceIds=[iid])
    az = r['Reservations'][0]['Instances'][0]['Placement']['AvailabilityZone']
    m = get_az_map()
    if az not in m:
        raise Exception(f'No public subnet in AZ {az}')
    ps = m[az]['subnet']
    pool = m[az]['pool']
    tags = make_tags(iid)
    ni = create_and_attach_eni(iid, ps, tags)
    try:
        alloc_id = find_free_pool_eip(pool)
        if alloc_id:
            print(f'Claiming pool EIP {alloc_id} for {iid} in {az}')
            ec2.associate_address(
                AllocationId=alloc_id, NetworkInterfaceId=ni, AllowReassociation=True)
        else:
            if pool:
                print(f'Pool in {az} exhausted ({len(pool)} EIP(s) all associated); allocating transient for {iid}')
            else:
                print(f'No pool configured for {az} (EIPS_PER_AZ=0); allocating per-instance EIP for {iid}')
            alloc_id = allocate_transient(iid, az)
            ec2.associate_address(AllocationId=alloc_id, NetworkInterfaceId=ni)
        print(f'Launch complete for {iid} in {az} with EIP {alloc_id}')
    except Exception as e:
        print(f'Cleanup after error: {e}')
        try:
            ec2.delete_network_interface(NetworkInterfaceId=ni)
        except Exception:
            pass
        raise


def find_successor(terminating_iid, az):
    """Find another in-service Healthy NAT instance in the same AZ."""
    try:
        g = asg_client.describe_auto_scaling_groups(AutoScalingGroupNames=[ASG_NAME])['AutoScalingGroups'][0]
    except Exception as e:
        print(f'describe_auto_scaling_groups failed: {e}')
        return None
    for i in g.get('Instances', []):
        if (i['InstanceId'] != terminating_iid and
                i.get('AvailabilityZone') == az and
                i.get('LifecycleState') == 'InService' and
                i.get('HealthStatus') == 'Healthy'):
            return i['InstanceId']
    return None


def get_managed_eni(iid):
    enis = ec2.describe_network_interfaces(Filters=[
        {'Name': 'tag:metaphor:managed', 'Values': ['true']},
        {'Name': 'tag:metaphor:instance', 'Values': [iid]}])['NetworkInterfaces']
    return enis[0] if enis else None


def migrate_pool_on_terminate(iid):
    """EIPS_PER_AZ=1 only: move the pool EIP from this terminating instance
    to the same-AZ successor (which currently holds a transient EIP)
    so the AZ's stable IP returns post-refresh. For EIPS_PER_AZ=0 there's
    no pool to move. For EIPS_PER_AZ>=2 the successor already holds a
    different pool EIP and the terminating instance's pool EIP just
    returns to the pool via the normal disassociate-but-don't-release
    path in terminate().
    """
    if EIPS_PER_AZ != 1:
        return
    try:
        inst = ec2.describe_instances(InstanceIds=[iid])['Reservations'][0]['Instances'][0]
    except Exception as e:
        print(f'describe_instances({iid}) failed: {e}')
        return
    az = inst['Placement']['AvailabilityZone']
    pool = get_az_map().get(az, {}).get('pool', [])
    if not pool:
        return
    slot = pool[0]
    try:
        slot_addr = ec2.describe_addresses(AllocationIds=[slot])['Addresses'][0]
    except Exception as e:
        print(f'describe_addresses({slot}) failed: {e}')
        return
    if slot_addr.get('InstanceId') != iid:
        return
    successor_iid = find_successor(iid, az)
    if not successor_iid:
        print(f'No same-AZ successor for {iid}; pool EIP {slot} will return to pool unowned')
        return
    succ_eni = get_managed_eni(successor_iid)
    if not succ_eni:
        print(f'Successor {successor_iid} has no managed ENI; cannot migrate')
        return
    succ_eni_id = succ_eni['NetworkInterfaceId']
    succ_alloc_before = succ_eni.get('Association', {}).get('AllocationId')
    tg = os.environ.get('TARGET_GROUP_ARN', '')
    if tg:
        try:
            elb_client.deregister_targets(TargetGroupArn=tg, Targets=[{'Id': iid, 'Port': 6081}])
            print(f'Deregistered {iid} from {tg}')
        except Exception as e:
            print(f'deregister_targets failed: {e}')
    try:
        ec2.associate_address(
            AllocationId=slot, NetworkInterfaceId=succ_eni_id,
            AllowReassociation=True)
        print(f'Migrated pool EIP {slot} from {iid} to {successor_iid} ENI {succ_eni_id}')
    except Exception as e:
        print(f'associate_address slot->successor failed: {e}')
        return
    if succ_alloc_before and succ_alloc_before != slot:
        try:
            a = ec2.describe_addresses(AllocationIds=[succ_alloc_before])['Addresses'][0]
            tag_dict = {t['Key']: t['Value'] for t in a.get('Tags', [])}
            if tag_dict.get('metaphor:auto-allocated') == 'true':
                ec2.release_address(AllocationId=succ_alloc_before)
                print(f'Released successor transient EIP {succ_alloc_before}')
        except Exception as e:
            print(f'release transient {succ_alloc_before} failed: {e}')


def terminate(iid):
    try:
        migrate_pool_on_terminate(iid)
    except Exception as e:
        print(f'migrate_pool_on_terminate({iid}) failed: {e}')
    enis = ec2.describe_network_interfaces(Filters=[
        {'Name': 'tag:metaphor:managed', 'Values': ['true']},
        {'Name': 'tag:metaphor:instance', 'Values': [iid]}])
    for n in enis['NetworkInterfaces']:
        ni = n['NetworkInterfaceId']
        if n.get('Association'):
            aid = n['Association'].get('AssociationId')
            alid = n['Association'].get('AllocationId')
            if aid:
                try:
                    ec2.disassociate_address(AssociationId=aid)
                except Exception as e:
                    print(f'disassociate {aid} failed: {e}')
                if alid:
                    try:
                        addr = ec2.describe_addresses(AllocationIds=[alid])['Addresses'][0]
                        tag_dict = {t['Key']: t['Value'] for t in addr.get('Tags', [])}
                        if tag_dict.get('metaphor:auto-allocated') == 'true':
                            ec2.release_address(AllocationId=alid)
                            print(f'Released auto-allocated EIP {alid}')
                        else:
                            print(f'Returned pool EIP {alid} to pool (kept allocated)')
                    except Exception as e:
                        print(f'Could not inspect/release EIP {alid}: {e}')
        if n.get('Attachment'):
            try:
                ec2.detach_network_interface(
                    AttachmentId=n['Attachment']['AttachmentId'], Force=True)
                for _ in range(30):
                    s = ec2.describe_network_interfaces(NetworkInterfaceIds=[ni])['NetworkInterfaces'][0]
                    if s['Status'] == 'available':
                        break
                    time.sleep(1)
            except Exception:
                pass
        try:
            ec2.delete_network_interface(NetworkInterfaceId=ni)
        except Exception:
            pass
        print(f'Cleaned up ENI {ni} for {iid}')


def handler(event, ctx):
    d = event['detail']
    iid = d['EC2InstanceId']
    hook = d['LifecycleHookName']
    asg = d['AutoScalingGroupName']
    try:
        if 'LAUNCHING' in d['LifecycleTransition']:
            launch(iid)
        else:
            terminate(iid)
    except Exception as e:
        print(f'Error: {e}')
    finally:
        # Always complete the hook. On launch failure the ABANDON default has
        # already been replaced by this CONTINUE only when we got this far;
        # an unhandled crash before this point lets the 300s heartbeat expire
        # and the launch hook's ABANDON discards the instance.
        asg_client.complete_lifecycle_action(
            LifecycleHookName=hook, AutoScalingGroupName=asg,
            InstanceId=iid, LifecycleActionResult='CONTINUE')

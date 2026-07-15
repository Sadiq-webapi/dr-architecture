"""
DR Failover Lambda

Triggered by a CloudWatch Alarm (via SNS or EventBridge) when the primary
region's health checks fail. Performs:
  1. Scale the DR Auto Scaling Group up to production capacity.
  2. Promote the DR RDS read replica to a standalone primary.
  3. Update the Route 53 record (or rely on native failover routing).
  4. Notify the on-call team via SNS once failover completes.

Environment variables expected:
  DR_REGION                 e.g. "us-west-2"
  DR_ASG_NAME                Auto Scaling Group name in the DR region
  DR_ASG_DESIRED_CAPACITY     desired capacity to scale to, e.g. "2"
  DR_DB_INSTANCE_ID          RDS read replica identifier to promote
  SNS_TOPIC_ARN              topic to publish failover status to
  HOSTED_ZONE_ID             Route 53 hosted zone (only needed if not using
                              Route 53 native failover routing)
  DNS_RECORD_NAME             e.g. "app.example.com"
  DR_ALB_DNS_NAME             DR ALB DNS name for the DNS update
  DR_ALB_ZONE_ID              DR ALB hosted zone ID
"""

import os
import boto3

DR_REGION = os.environ["DR_REGION"]
DR_ASG_NAME = os.environ["DR_ASG_NAME"]
DR_ASG_DESIRED_CAPACITY = int(os.environ.get("DR_ASG_DESIRED_CAPACITY", "2"))
DR_DB_INSTANCE_ID = os.environ["DR_DB_INSTANCE_ID"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
HOSTED_ZONE_ID = os.environ.get("HOSTED_ZONE_ID")
DNS_RECORD_NAME = os.environ.get("DNS_RECORD_NAME")
DR_ALB_DNS_NAME = os.environ.get("DR_ALB_DNS_NAME")
DR_ALB_ZONE_ID = os.environ.get("DR_ALB_ZONE_ID")

autoscaling = boto3.client("autoscaling", region_name=DR_REGION)
rds = boto3.client("rds", region_name=DR_REGION)
route53 = boto3.client("route53")
sns = boto3.client("sns", region_name=DR_REGION)


def notify(subject, message):
    sns.publish(TopicArn=SNS_TOPIC_ARN, Subject=subject, Message=message)


def scale_up_dr_asg():
    autoscaling.update_auto_scaling_group(
        AutoScalingGroupName=DR_ASG_NAME,
        MinSize=DR_ASG_DESIRED_CAPACITY,
        DesiredCapacity=DR_ASG_DESIRED_CAPACITY,
    )


def promote_dr_database():
    rds.promote_read_replica(DBInstanceIdentifier=DR_DB_INSTANCE_ID)
    waiter = rds.get_waiter("db_instance_available")
    waiter.wait(DBInstanceIdentifier=DR_DB_INSTANCE_ID)


def update_dns():
    if not (HOSTED_ZONE_ID and DNS_RECORD_NAME and DR_ALB_DNS_NAME and DR_ALB_ZONE_ID):
        # Skip: assume Route 53 native failover routing policy is handling this instead.
        return
    route53.change_resource_record_sets(
        HostedZoneId=HOSTED_ZONE_ID,
        ChangeBatch={
            "Changes": [
                {
                    "Action": "UPSERT",
                    "ResourceRecordSet": {
                        "Name": DNS_RECORD_NAME,
                        "Type": "A",
                        "AliasTarget": {
                            "HostedZoneId": DR_ALB_ZONE_ID,
                            "DNSName": DR_ALB_DNS_NAME,
                            "EvaluateTargetHealth": True,
                        },
                    },
                }
            ]
        },
    )


def handler(event, context):
    try:
        notify("DR Failover Started", f"Failover triggered. Event: {event}")

        scale_up_dr_asg()
        notify("DR Failover Progress", "DR Application Tier scaling up.")

        promote_dr_database()
        notify("DR Failover Progress", "DR database promoted to primary.")

        update_dns()
        notify("DR Failover Complete", "Traffic now routed to DR region (us-west-2).")

        return {"status": "success"}
    except Exception as exc:  # noqa: BLE001
        notify("DR Failover FAILED", f"Failover encountered an error: {exc}")
        raise

# DR Failover / Fail-Back Runbook

## Automated Failover Sequence

1. **Detect Failure** — CloudWatch health checks identify the primary region (`us-east-1`) is unresponsive (ALB health checks, instance status, or database availability failing).
2. **Trigger Automation** — CloudWatch alarm invokes the `dr-failover` Lambda function (via SNS or EventBridge).
3. **Scale DR Environment** — Lambda scales the DR Auto Scaling Group from 0–1 up to production capacity and promotes the standby RDS read replica to a standalone primary.
4. **Update DNS** — Route 53 failover routing (or the Lambda's direct `UPSERT`) switches traffic to the DR region's load balancer.
5. **Resume Operations** — Application traffic flows through `us-west-2`; SNS notifies the on-call team that failover is complete.

Target metrics:
- **RTO (Recovery Time Objective):** define and validate via drills (Step 8 below)
- **RPO (Recovery Point Objective):** bounded by replication lag — monitor `ReplicaLag` CloudWatch metric on the RDS read replica

## Manual Trigger (single-click alternative)

If you prefer a manual trigger instead of a fully automated CloudWatch alarm:

```bash
aws lambda invoke \
  --function-name dr-failover \
  --region us-west-2 \
  --payload '{"trigger":"manual","reason":"primary region outage"}' \
  response.json
```

## Fail-Back Procedure (once primary region is healthy again)

1. Re-provision / repair the primary region infrastructure with Terraform (`terraform/environments/primary`).
2. Re-establish replication in reverse: configure the (now-promoted) DR database as the replication source for a new primary-region read replica.
3. Once replication lag reaches near-zero, promote the primary-region replica back to the writer.
4. Scale the primary Application Tier ASG back to production capacity.
5. Update Route 53 to route back to the primary ALB.
6. Scale the DR Application Tier ASG back down to 0–1 standby capacity.
7. Confirm via CloudWatch that the primary region is serving all traffic and DR is back in standby mode.

## DR Drill Checklist (run quarterly)

- [ ] Simulate primary region outage (e.g., disable primary ALB target group or induce a controlled health-check failure)
- [ ] Confirm CloudWatch alarm fires and invokes the Lambda failover function
- [ ] Time the full sequence — confirm it completes within target RTO
- [ ] Validate data integrity on the DR database post-failover — confirm no data loss beyond target RPO
- [ ] Execute the fail-back procedure and confirm the primary region resumes serving traffic
- [ ] Document findings and update this runbook with any gaps found

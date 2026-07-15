# Project 2: Disaster Recovery Architecture — Original Spec

**Goal:** If the entire primary region goes down, the application fails over to a secondary region automatically (or with a single trigger), with no data loss and minimal downtime.

## Architecture Overview

- **Primary Region:** US-EAST-1 (Load Balancer → Application Tier → Primary Database)
- **DR Region:** US-WEST-2 (Standby Environment, scalable on failover)
- **Cross-Region Replication** between primary and standby databases
- **Automated Backups:** S3 Backup + EBS Snapshots in both regions
- **Infrastructure as Code:** Terraform for both regions
- **DR Orchestration:** Route 53 → Lambda → CloudWatch → SNS

## End-to-End Integration Steps

### Step 1: Define Infrastructure as Code
1. Write Terraform modules for the application stack: VPC, Load Balancer, Application Tier (EC2/ASG or EKS), and Database — parameterized by region.
2. Use the same Terraform modules to provision both the Primary Region (US-EAST-1) and the DR Region (US-WEST-2), keeping the environments identical in structure.
3. Store Terraform state remotely (S3 backend with DynamoDB locking) so both regions' infrastructure stays consistent and auditable.

### Step 2: Stand Up the Primary Region
4. Deploy the Load Balancer, Application Tier instances, and the Primary Database in US-EAST-1.
5. Configure the Application Tier in an Auto Scaling Group so it can handle normal production load.
6. Point production DNS (Route 53) at the Primary Region's Load Balancer.

### Step 3: Stand Up the DR Region as a Standby
7. Deploy a minimal-footprint Standby Environment in US-WEST-2 — same architecture, scaled down (e.g., 0–1 instances) to save cost until failover is needed.
8. Deploy a Standby Database in US-WEST-2, configured to receive replicated data (e.g., RDS Cross-Region Read Replica, or native database replication).
9. Deploy the DR Load Balancer and Application Tier definitions so they're ready to scale up instantly.

### Step 4: Configure Cross-Region Replication
10. Enable continuous database replication from the Primary Database to the Standby Database.
11. Monitor replication lag to ensure the DR region's data stays close to real-time.
12. Validate that write operations on the primary are reflected on the standby within your target Recovery Point Objective (RPO).

### Step 5: Automate Backups in Both Regions
13. Configure automated S3 backups and EBS Snapshots on a schedule in the Primary Region.
14. Replicate those backups (S3 Cross-Region Replication, and copy EBS Snapshots) into the DR Region as a second layer of protection beyond live replication.
15. Set retention and lifecycle policies so backups are pruned automatically without manual cleanup.

### Step 6: Build the DR Orchestration and Monitoring Pipeline
16. Configure Amazon CloudWatch to continuously monitor the health of the Primary Region (load balancer health checks, instance status, database availability).
17. Create an AWS Lambda function that automates the failover sequence: scale up the DR Application Tier, promote the Standby Database, and update DNS.
18. Configure Route 53 health checks and failover routing policy so DNS can redirect to the DR region.
19. Configure Amazon SNS to alert the on-call team the moment a failure is detected or a failover is triggered.

### Step 7: Implement the Failover Process
20. Detect Failure — CloudWatch health checks identify the Primary Region is unresponsive.
21. Trigger Automation — CloudWatch alarm invokes the Lambda failover function.
22. Scale DR Environment — Lambda scales the standby Application Tier up to production capacity and promotes the Standby Database to primary.
23. Update DNS — Route 53 failover routing switches traffic to the DR region's load balancer.
24. Resume Operations — Application traffic now flows through US-WEST-2; SNS notifies the team that failover is complete.

### Step 8: Test and Validate the DR Plan
25. Run a scheduled DR drill (e.g., quarterly) by simulating a primary region outage and confirming the automated failover completes within your target Recovery Time Objective (RTO).
26. Validate data integrity in the DR region after failover — confirm no critical data loss beyond your RPO.
27. Document a one-click 'fail back' procedure using the same Terraform + Lambda automation to return operations to the Primary Region once it's healthy again.

# Running Labs Locally with Floci ($0 AWS Cost)

You can run supported labs on your own machine with [Floci](https://github.com/floci-io/floci), a free, MIT-licensed local AWS emulator. Floci requires no AWS account, no credit card, and no auth token.

Because Floci emulates AWS APIs locally and runs real Docker containers for EC2, Lambda, and RDS, it fits Terraform practice, AWS CLI drills, and single-VPC labs well. Some deep networking behaviors still require a real AWS account; check the compatibility table below before starting a lab.

---

### Which Labs Work on Floci?

| Lab | Terraform Apply / Destroy | Hands-on Lesson Behavior on Floci |
|---|---|---|
| **L1: IAM Guardrails** | Works | Creates Budgets, CloudWatch Logs, EBS encryption, and IAM roles. Note: IAM explicit-deny enforcement is off by default and Budgets stays at `$0`. |
| **L10: VPC Peering** | Works (control plane) | **Use real AWS for the lesson.** Cross-VPC ping/HTTP does not route across separate VPC Docker bridges in Floci. |
| **L11: VPC Endpoints** | Works (with `enable_eic_prefix = false`) | **Partial.** Bastion + Private EC2, S3, DynamoDB, and CloudWatch Logs work, but Stage 1 timeout and Gateway/Interface Endpoint routing are control-plane only. |
| **L12: Bastion SSH Jump** | Works | Real SSH jump into Bastion and Private EC2 containers works end to end. |
| **Core AWS CLI / App Labs** (S3, DynamoDB, SQS, SNS, KMS, Secrets Manager, SSM, Lambda, API Gateway v2, RDS, Step Functions, EventBridge) | Works | Full local execution with zero AWS cost. |

---

### Prerequisites

- **Docker Engine 23.0+** and **Docker Compose v2+** (Linux native Docker, or OrbStack / Colima / Docker Desktop on macOS)
- **Terraform 1.6+**
- **AWS CLI v2**

---

### Step 1: Start Floci on Your Machine

Create a separate folder for Floci outside your lab repo (for example `~/floci`), add a `docker-compose.yml`, and start it:

```yaml
services:
  floci:
    image: floci/floci:latest
    container_name: floci
    restart: unless-stopped
    ports:
      - "4566:4566"
      - "6379-6399:6379-6399"
      - "7001-7099:7001-7099"
      - "9200-9299:9200-9299"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ./data:/app/data
    environment:
      FLOCI_STORAGE_MODE: hybrid
      FLOCI_SERVICES_DOCKER_NETWORK: floci_default
      FLOCI_SERVICES_RDS_PROXY_BASE_PORT: "7001"
      FLOCI_SERVICES_UI_ENABLED: "true"
      FLOCI_TLS_ENABLED: "true"
    networks:
      floci_default:
        aliases:
          - floci
          - localhost.floci.io

networks:
  floci_default:
    name: floci_default
```

Start Floci:

```bash
mkdir -p ~/floci/data && cd ~/floci
docker compose up -d
docker compose ps
```

Floci listens on `http://localhost:4566`. The optional Web Console starts on first visit at `http://localhost:4566/_floci/ui` (port `4500`).

---

### Step 2: Configure an AWS CLI Profile for Floci

Add a dedicated `floci` profile so your local tests never mix with your real AWS credentials.

In `~/.aws/config`:

```ini
[profile floci]
region = ap-southeast-1
endpoint_url = http://localhost:4566
```

In `~/.aws/credentials`:

```ini
[floci]
aws_access_key_id = test
aws_secret_access_key = test
```

Verify the connection:

```bash
aws sts get-caller-identity --profile floci
```

Expected output shows `"Account": "000000000000"`.

---

### Step 3: Create a Dedicated SSH Key for Local Labs

Generate a throwaway SSH key pair for your Floci EC2 instances:

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/floci_lab
cat ~/.ssh/floci_lab.pub
```

Copy the single line printed by `cat ~/.ssh/floci_lab.pub`.

---

### Step 4: Run a Lab in a Separate Terraform Workspace

Always isolate Floci state from real AWS state with a dedicated Terraform workspace (`floci` vs `default`):

```bash
cd aws-lab-terraform/labs/L11-vpc-endpoints

# 1. Copy the Floci variable template (floci.tfvars is git-ignored)
cp floci.tfvars.example floci.tfvars
```

Edit `floci.tfvars`:
- Set `floci_endpoint = "http://localhost:4566"` (or your Linux host IP if running Floci remotely)
- Set `floci_account_id = "test"` so resources match `--profile floci` (`000000000000`)
- Paste your `~/.ssh/floci_lab.pub` into `public_key`

Then initialize, switch to the `floci` workspace, and apply:

```bash
terraform init
terraform workspace select -or-create floci
terraform plan  -var-file=floci.tfvars
terraform apply -var-file=floci.tfvars
```

Verify created resources with AWS CLI:

```bash
export AWS_PROFILE=floci
aws s3 ls
aws dynamodb list-tables
```

---

### Step 5: SSH into Bastion and Private EC2 Containers

Floci maps EC2 SSH ports starting at `2200` on the Docker host (`2200` for the first instance, `2201` for the second). Check exact ports with `docker ps --filter "name=floci-aws-ec2"`.

Use `-o IdentitiesOnly=yes` so your SSH agent does not trigger `Too many authentication failures`:

```bash
# Connect to Bastion
ssh -o IdentitiesOnly=yes -i ~/.ssh/floci_lab -p 2200 root@localhost

# Jump through Bastion to the Private instance (10.0.2.10) in one command
ssh -o IdentitiesOnly=yes -i ~/.ssh/floci_lab \
  -o ProxyCommand="ssh -o IdentitiesOnly=yes -i ~/.ssh/floci_lab -p 2200 -W %h:%p root@localhost" \
  root@10.0.2.10
```

Inside a Floci AL2023 EC2 container, install `awscli` and point it at `http://floci:4566` if the lab does not bootstrap it via `user_data`:

```bash
dnf install -y awscli
export AWS_ENDPOINT_URL=http://floci:4566
export AWS_DEFAULT_REGION=ap-southeast-1
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test

aws s3 ls
aws dynamodb scan --table-name saa-l11-items
```

---

### Step 6: Clean Up and Switch Back to Real AWS

```bash
# Destroy local lab resources and EC2 containers
terraform destroy -var-file=floci.tfvars

# Switch back to the default workspace for real AWS
terraform workspace select default
unset AWS_PROFILE
```

To reset all Floci state completely:

```bash
cd ~/floci && docker compose down && rm -rf ./data/* && docker compose up -d
```

---

### Key Differences to Keep in Mind for AWS SAA Study

1. **IAM policy denial is off by default:** Testing `AccessDenied` on read-only roles requires real AWS (or explicitly enabling Floci IAM enforcement).
2. **SNS to SQS works without an SQS resource policy:** On real AWS and on the SAA exam, an explicit `sqs:SendMessage` policy on the queue is mandatory.
3. **VPC Peering and VPC Endpoints are control-plane only:** Use real AWS when practicing cross-VPC packet routing, Gateway Endpoint prefix-list routes, and NAT Gateway traffic paths.
4. **Never expose port `4566` publicly:** Floci accepts requests without real AWS authentication by default. Keep it on `localhost` or a private VPN.

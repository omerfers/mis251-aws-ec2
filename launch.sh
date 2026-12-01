#!/usr/bin/env bash
# MIS 251 — launch an Ubuntu EC2 instance and publish the static CV with Apache2.
# Run this inside AWS CloudShell (or any shell with AWS credentials) in the target account.
#
#   curl -fsSL https://raw.githubusercontent.com/omerfers/mis251-aws-ec2/main/launch.sh | bash

set -euo pipefail

REGION="${MIS251_REGION:-eu-north-1}"
NAME="mis-251-homework"
SG_NAME="mis251-cv-sg"
KEY_NAME="mis251-key-aws"
INSTANCE_TYPE="${MIS251_INSTANCE_TYPE:-t3.micro}"

echo "==> Region: $REGION"

# ---------------------------------------------------------------- identity
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
echo "    AWS account: $ACCOUNT"

# ---------------------------------------------------------------- key pair
if aws ec2 describe-key-pairs --region "$REGION" --key-names "$KEY_NAME" >/dev/null 2>&1; then
  echo "==> Key pair $KEY_NAME already exists (reusing)"
  KEY_ARGS=(--key-name "$KEY_NAME")
  KEY_FILE=""
else
  echo "==> Creating key pair $KEY_NAME"
  KEY_FILE="$HOME/$KEY_NAME.pem"
  aws ec2 create-key-pair \
    --region "$REGION" \
    --key-name "$KEY_NAME" \
    --key-type rsa \
    --key-format pem \
    --query "KeyMaterial" \
    --output text > "$KEY_FILE"
  chmod 600 "$KEY_FILE"
  echo "    private key saved to $KEY_FILE"
  KEY_ARGS=(--key-name "$KEY_NAME")
fi

# ---------------------------------------------------------------- AMI
echo "==> Finding the Ubuntu 26.04 LTS AMI"
AMI_ID="$(
  aws ssm get-parameter \
    --region "$REGION" \
    --name "/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id" \
    --query "Parameter.Value" \
    --output text 2>/dev/null || true
)"

if [ -z "${AMI_ID:-}" ] || [ "$AMI_ID" = "None" ]; then
  AMI_ID="$(
    aws ec2 describe-images \
      --region "$REGION" \
      --owners 099720109477 \
      --filters \
        "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*" \
        "Name=state,Values=available" \
      --query "sort_by(Images,&CreationDate)[-1].ImageId" \
      --output text
  )"
fi

if [ -z "${AMI_ID:-}" ] || [ "$AMI_ID" = "None" ]; then
  echo "!! Could not find an Ubuntu 26.04 AMI in $REGION." >&2
  exit 1
fi
echo "    $AMI_ID"

# ---------------------------------------------------------------- VPC
echo "==> Finding the default VPC"
VPC_ID="$(
  aws ec2 describe-vpcs \
    --region "$REGION" \
    --filters Name=isDefault,Values=true \
    --query "Vpcs[0].VpcId" \
    --output text
)"

if [ -z "${VPC_ID:-}" ] || [ "$VPC_ID" = "None" ]; then
  echo "!! This account has no default VPC in $REGION." >&2
  echo "   Create one in the VPC console (Actions > Create default VPC) and rerun." >&2
  exit 1
fi
echo "    $VPC_ID"

# ---------------------------------------------------------------- security group
echo "==> Preparing security group $SG_NAME"
SG_ID="$(
  aws ec2 describe-security-groups \
    --region "$REGION" \
    --filters Name=group-name,Values="$SG_NAME" Name=vpc-id,Values="$VPC_ID" \
    --query "SecurityGroups[0].GroupId" \
    --output text 2>/dev/null || true
)"

if [ -z "${SG_ID:-}" ] || [ "$SG_ID" = "None" ]; then
  SG_ID="$(
    aws ec2 create-security-group \
      --region "$REGION" \
      --group-name "$SG_NAME" \
      --description "MIS251 CV lab: SSH, HTTP, HTTPS" \
      --vpc-id "$VPC_ID" \
      --query "GroupId" \
      --output text
  )"
fi

for port in 22 80 443; do
  aws ec2 authorize-security-group-ingress \
    --region "$REGION" \
    --group-id "$SG_ID" \
    --protocol tcp \
    --port "$port" \
    --cidr 0.0.0.0/0 >/dev/null 2>&1 || true
done
echo "    $SG_ID"

# ---------------------------------------------------------------- bootstrap script
echo "==> Downloading user-data"
USER_DATA="$(mktemp)"
trap 'rm -f "$USER_DATA"' EXIT
curl -fsSL \
  https://raw.githubusercontent.com/omerfers/mis251-aws-ec2/main/user-data.sh \
  -o "$USER_DATA"

launch() {
  aws ec2 run-instances \
    --region "$REGION" \
    --image-id "$AMI_ID" \
    --instance-type "$1" \
    --security-group-ids "$SG_ID" \
    "${KEY_ARGS[@]}" \
    --associate-public-ip-address \
    --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=30,VolumeType=gp3,DeleteOnTermination=true}' \
    --user-data "file://$USER_DATA" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" \
    --query "Instances[0].InstanceId" \
    --output text
}

echo "==> Launching $INSTANCE_TYPE"
if ! INSTANCE_ID="$(launch "$INSTANCE_TYPE" 2>/dev/null)"; then
  echo "!! $INSTANCE_TYPE failed, trying t2.micro" >&2
  INSTANCE_ID="$(launch t2.micro)"
fi
echo "    $INSTANCE_ID"

echo "==> Waiting for the instance to be running"
aws ec2 wait instance-running --region "$REGION" --instance-ids "$INSTANCE_ID"

PUBLIC_IP="$(
  aws ec2 describe-instances \
    --region "$REGION" \
    --instance-ids "$INSTANCE_ID" \
    --query "Reservations[0].Instances[0].PublicIpAddress" \
    --output text
)"

echo
echo "Instance ID : $INSTANCE_ID"
echo "Public IP   : $PUBLIC_IP"
echo "URL         : http://$PUBLIC_IP"
echo

echo "==> Waiting for Apache2 to serve the page (up to 3 minutes)"
for _ in $(seq 1 36); do
  if curl -fsS --max-time 3 "http://$PUBLIC_IP" 2>/dev/null | grep -q "Ömer Faruk Ersakay"; then
    echo
    echo "=============================================="
    echo " DONE — site is live"
    echo "=============================================="
    echo " URL         : http://$PUBLIC_IP"
    echo " Instance ID : $INSTANCE_ID"
    echo " Region      : $REGION"
    echo "=============================================="
    exit 0
  fi
  sleep 5
done

echo "!! The instance is running, but the page is not responding yet."
echo "   Wait a minute, then open http://$PUBLIC_IP"
echo "   To check the bootstrap log, use EC2 Instance Connect and run:"
echo "   sudo tail -n 100 /var/log/cloud-init-output.log"

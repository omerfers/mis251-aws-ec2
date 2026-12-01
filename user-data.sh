#!/bin/bash
set -euxo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y apache2

curl -fsSL https://raw.githubusercontent.com/omerfers/mis251-aws-ec2/main/index.html \
  -o /var/www/html/index.html

chown root:root /var/www/html/index.html
chmod 644 /var/www/html/index.html

systemctl enable apache2
systemctl restart apache2

# MIS 251 — AWS EC2 Static CV

Single-file CV website for the **MIS 251 Information Technology Infrastructures**
hands-on cloud lab: hosting a static site on Amazon EC2 with Apache2.

Everything is inside [`index.html`](index.html): HTML, CSS and JavaScript. There
are no external `styles.css` or `app.js` files, so the page works when copied to
`/var/www/html/index.html` on the EC2 instance.

## What the page contains

- Name, role, summary and contact details
- Skills, education (Boğaziçi University) and languages
- Light/dark theme toggle (saved in `localStorage`)
- Responsive layout and print styles

## 1. Launch the EC2 instance

Use the AWS Console in **Europe (Stockholm) / eu-north-1**:

| Setting | Value |
| --- | --- |
| Name | `mis-251-homework` |
| AMI | Ubuntu Server 26.04 LTS (Free tier eligible) |
| Instance type | `t3.micro` (or `t2.micro` if that is Free Tier in your region) |
| Key pair | `mis251-key-aws` (RSA, `.pem`) |
| Auto-assign public IP | Enabled |
| Security group | SSH 22, HTTP 80, HTTPS 443 from `0.0.0.0/0` |
| Storage | 30 GiB `gp3` |

Wait until the instance state is **Running** and copy its **Public IPv4** address.

## 2. Connect with EC2 Instance Connect

EC2 → select `mis-251-homework` → **Connect** → **EC2 Instance Connect** →
username `ubuntu` → **Connect**.

## 3. Install Apache2

```bash
sudo apt update
sudo apt install -y apache2
```

Check the default page first:

```bash
curl -I http://localhost
```

## 4. Publish the CV

### Option A — one command (uses this GitHub repository)

```bash
sudo curl -fsSL https://raw.githubusercontent.com/omerfers/mis251-aws-ec2/main/index.html \
  -o /var/www/html/index.html
sudo chown root:root /var/www/html/index.html
sudo chmod 644 /var/www/html/index.html
```

### Option B — copy and paste with nano

```bash
cd /var/www/html
sudo rm -f index.html
sudo nano -w index.html
```

Paste the entire contents of `index.html`, then save with `Ctrl+O`, `Enter`,
`Ctrl+X`.

### Option C — upload from your computer

```bash
scp -i ~/Downloads/mis251-key-aws.pem index.html ubuntu@<PUBLIC_IP>:/tmp/index.html
```

Then on the instance:

```bash
sudo mv /tmp/index.html /var/www/html/index.html
```

## 5. Verify

Open `http://<PUBLIC_IP>` (use **http://**, not https://).

```bash
curl -I http://localhost
```

A healthy Apache2 response includes `HTTP/1.1 200 OK`.

## 6. Submission evidence

Capture:

1. EC2 **Instance summary** showing `Running` and the Public IPv4.
2. The live page in the browser with `http://<PUBLIC_IP>` visible in the URL bar.
3. Optional: an incognito window loading the same page.

## 7. Cleanup after grading

Do **not** just stop the instance — the 30 GiB EBS volume is still billed.

EC2 → Instances → select `mis-251-homework` → **Instance state** →
**Terminate (delete) instance** → confirm.

Then check **Billing and Cost Management** and confirm the spend is `$0.00`.

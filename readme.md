# Spring Boot Application Deployment Guide

A complete step-by-step guide to deploy a Spring Boot application on an AWS EC2 instance using Terraform, SSH, systemd, and Nginx reverse proxy with SSL/TLS support.

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [SSH Setup](#ssh-setup)
3. [EC2 Instance Configuration](#ec2-instance-configuration)
4. [Build & Deploy Application](#build--deploy-application)
5. [Systemd Service Configuration](#systemd-service-configuration)
6. [Nginx Reverse Proxy Setup](#nginx-reverse-proxy-setup)
7. [SSL/TLS Certificate Setup](#ssltls-certificate-setup)
8. [Troubleshooting](#troubleshooting)
9. [Verification Checklist](#verification-checklist)

---

## Prerequisites

Before starting, ensure you have:

- **Terraform**: Infrastructure as code tool installed
- **AWS Account**: With EC2 permissions
- **Java Application**: Built JAR file (e.g., `hello-world-1.0.0.jar`)
- **SSH Client**: For connecting to EC2 instance
- **Domain Name** (optional): If using Let's Encrypt SSL

---

## SSH Setup

### Step 1: Generate SSH Key Pair

Generate an Ed25519 SSH key for secure authentication:

```bash
ssh-keygen -t ed25519 -C "your-email@example.com"
```

This creates:
- **Private Key**: `~/.ssh/id_ed25519` (keep this secure)
- **Public Key**: `~/.ssh/id_ed25519.pub` (add to EC2)

### Step 2: Store Terraform Key

If using Terraform to manage your EC2 instance, ensure your key is properly secured:

```bash
chmod 400 "terraform/terra-key"
```

---

## EC2 Instance Configuration

### Step 3: Update System Packages

SSH into your EC2 instance:

```bash
ssh -i "terraform/terra-key" ubuntu@<YOUR_EC2_PUBLIC_IP>
```

Once connected, update all packages:

```bash
sudo apt update
sudo apt upgrade -y
```

### Step 4: Install Java Runtime

Install Java 17 (required for running Spring Boot):

```bash
sudo apt install openjdk-17-jre-headless -y
```

Verify installation:

```bash
java -version
```

---

## Build & Deploy Application

### Step 5: Transfer JAR File to EC2

From your local machine, use SCP to copy the built JAR:

```bash
scp -i "terraform/terra-key" backend/target/hello-world-1.0.0.jar ubuntu@<YOUR_EC2_PUBLIC_IP>:~/hello-world-1.0.0.jar
```

Verify the file exists on the instance:

```bash
ssh -i "terraform/terra-key" ubuntu@<YOUR_EC2_PUBLIC_IP> ls -lh ~/hello-world-1.0.0.jar
```

---

## Systemd Service Configuration

### Step 6: Create Systemd Service File

Create a service file to manage your Spring Boot application:

```bash
sudo vim /etc/systemd/system/hello-world.service
```

Add the following content:

```ini
[Unit]
Description=Hello World Spring Boot Application
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/home/ubuntu
ExecStart=/usr/bin/java -jar /home/ubuntu/hello-world-1.0.0.jar
Restart=always
RestartSec=10
StandardOutput=append:/home/ubuntu/application.log
StandardError=append:/home/ubuntu/error.log

[Install]
WantedBy=multi-user.target
```

**Configuration Details:**
- `Type=simple`: Service runs in foreground
- `User=ubuntu`: Runs as ubuntu user (safer than root)
- `Restart=always`: Automatically restarts on failure
- `RestartSec=10`: Wait 10 seconds before restart
- Logs are written to `/home/ubuntu/application.log` and `/home/ubuntu/error.log`

### Step 7: Enable & Start Service

```bash
# Create log directories if needed
mkdir -p /var/log
chmod 755 /var/log

# Reload systemd daemon to recognize new service
sudo systemctl daemon-reload

# Enable service to start on boot
sudo systemctl enable hello-world.service

# Start the service
sudo systemctl start hello-world.service

# Check service status
sudo systemctl status hello-world.service
```

View application logs:

```bash
tail -f /home/ubuntu/application.log
tail -f /home/ubuntu/error.log
```

---

## Nginx Reverse Proxy Setup

### Step 8: Install Nginx

```bash
sudo apt install nginx -y
```

### Step 9: Create Nginx Configuration

Navigate to the Nginx sites directory:

```bash
cd /etc/nginx/sites-available
sudo nano /etc/nginx/sites-available/hello-world.conf
```

Add the following configuration:

```nginx
http {
    # Rate Limiting Configuration
    # Defines a shared memory zone for rate limiting
    # Stores up to 160k IP addresses in 10MB memory
    # Limits requests to 100 per minute per IP
    limit_req_zone $binary_remote_addr zone=api_limit:10m rate=100r/m;

    # --- SERVER BLOCK 1: HTTP Redirect ---
    # Redirects all HTTP traffic to HTTPS
    server {
        listen 80;
        listen [::]:80;
        server_name _;

        return 301 https://$host$request_uri;
    }

    # --- SERVER BLOCK 2: HTTPS Proxy ---
    # Handles HTTPS traffic and proxies to Spring Boot on port 8181
    server {
        listen 443 ssl;
        listen [::]:443 ssl;
        server_name _;

        # SSL Certificate Paths
        ssl_certificate /etc/ssl/certs/nginx-selfsigned.crt;
        ssl_certificate_key /etc/ssl/private/nginx-selfsigned.key;

        # SSL Security Settings
        ssl_protocols TLSv1.2 TLSv1.3;
        ssl_ciphers HIGH:!aNULL:!MD5;

        location / {
            # --- Rate Limiting ---
            # Burst allows 5 extra requests with no delay
            limit_req zone=api_limit burst=5 nodelay;
            limit_req_status 429;

            # --- Reverse Proxy Configuration ---
            proxy_pass http://localhost:8181;

            # --- Forward Headers ---
            # Passes original host header
            proxy_set_header Host $host;
            # Passes real client IP
            proxy_set_header X-Real-IP $remote_addr;
            # Passes all IPs the request passed through
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            # Passes whether connection was HTTP or HTTPS
            proxy_set_header X-Forwarded-Proto $scheme;
            # Passes the port Nginx is listening on
            proxy_set_header X-Forwarded-Port $server_port;
        }
    }
}
```

**Traffic Flow:**
```
Browser (Port 80/443) → Nginx → Port 8181 → Spring Boot Application
```

### Step 10: Enable Configuration

```bash
# Remove default configuration if it exists
sudo rm -f /etc/nginx/sites-enabled/default

# Create symlink to enable the configuration
sudo ln -s /etc/nginx/sites-available/hello-world.conf /etc/nginx/sites-enabled/

# Test Nginx syntax
sudo nginx -t
```

Expected output:
```
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
```

### Step 11: Start Nginx

```bash
# Restart Nginx
sudo systemctl restart nginx

# Verify status
sudo systemctl status nginx

# Verify Java app is still running
sudo systemctl status hello-world.service
```

---

## SSL/TLS Certificate Setup

Choose one option based on your setup:

### Option A: Self-Signed Certificate (No Domain)

Use this for testing or internal deployments:

```bash
# Install OpenSSL
sudo apt install openssl -y

# Generate self-signed certificate (valid for 365 days)
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/ssl/private/nginx-selfsigned.key \
    -out /etc/ssl/certs/nginx-selfsigned.crt
```

When prompted, enter certificate details (organization name, location, etc.)

### Option B: Let's Encrypt Certificate (With Domain)

Use this for production with a registered domain:

#### Step 1: Update Nginx Configuration

Edit your Nginx config to include your domain:

```bash
sudo nano /etc/nginx/sites-enabled/hello-world.conf
```

Update both `server_name` lines:

```nginx
server_name yourdomain.com www.yourdomain.com;
```

#### Step 2: Install Certbot

```bash
sudo apt update
sudo apt install certbot python3-certbot-nginx -y
```

#### Step 3: Obtain Certificate

```bash
sudo certbot --nginx -d yourdomain.com -d www.yourdomain.com
```

Follow the interactive prompts to complete setup.

#### Step 4: Auto-Renewal

Let's Encrypt certificates expire every 90 days. Enable auto-renewal:

```bash
sudo systemctl enable certbot.timer
sudo systemctl start certbot.timer
```

---

## Troubleshooting

### Application Not Responding

Check if the Java service is running:

```bash
sudo systemctl status hello-world.service
tail -f /home/ubuntu/application.log
```

### Nginx Configuration Errors

Test configuration syntax:

```bash
sudo nginx -t
```

View Nginx error logs:

```bash
sudo tail -f /var/log/nginx/error.log
```

### SSL Certificate Issues

Check certificate expiration:

```bash
sudo openssl x509 -in /etc/ssl/certs/nginx-selfsigned.crt -text -noout
```

For Let's Encrypt, check renewal status:

```bash
sudo certbot renew --dry-run
```

### Port Conflicts

Check if ports 80, 443, or 8181 are already in use:

```bash
sudo lsof -i :80
sudo lsof -i :443
sudo lsof -i :8181
```

### Rate Limiting Issues

If legitimate users are hitting rate limits, adjust in Nginx config:

```nginx
rate=100r/m;      # Change to higher rate
burst=5 nodelay;  # Increase burst capacity
```

---

## Verification Checklist

After completing all steps, verify:

- [ ] SSH key is properly secured (`chmod 400`)
- [ ] Java 17 is installed: `java -version`
- [ ] JAR file is transferred to `/home/ubuntu/hello-world-1.0.0.jar`
- [ ] Systemd service is enabled: `sudo systemctl status hello-world.service`
- [ ] Service logs are being written: `tail -f /home/ubuntu/application.log`
- [ ] Nginx is running: `sudo systemctl status nginx`
- [ ] Nginx configuration is valid: `sudo nginx -t`
- [ ] SSL certificate is in place: `ls /etc/ssl/certs/nginx-selfsigned.crt`
- [ ] HTTP traffic redirects to HTTPS
- [ ] Application responds on HTTPS port (443)

---

## Quick Reference Commands

```bash
# Service Management
sudo systemctl start hello-world.service
sudo systemctl stop hello-world.service
sudo systemctl restart hello-world.service
sudo systemctl status hello-world.service

# View Logs
tail -f /home/ubuntu/application.log
tail -f /home/ubuntu/error.log
tail -f /var/log/nginx/access.log
tail -f /var/log/nginx/error.log

# Nginx Management
sudo systemctl restart nginx
sudo systemctl stop nginx
sudo nginx -t  # Test configuration

# SSH Connection
ssh -i "terraform/terra-key" ubuntu@<YOUR_EC2_PUBLIC_IP>

# Copy Files
scp -i "terraform/terra-key" local-file ubuntu@<YOUR_EC2_PUBLIC_IP>:~/remote-location
```

---

## Additional Resources

- [Spring Boot Documentation](https://spring.io/projects/spring-boot)
- [Nginx Documentation](https://nginx.org/en/docs/)
- [Let's Encrypt](https://letsencrypt.org/)
- [Systemd Manual](https://systemd.io/)
- [AWS EC2 User Guide](https://docs.aws.amazon.com/ec2/)

---

**Created**: February 2026  
**Last Updated**: February 2026

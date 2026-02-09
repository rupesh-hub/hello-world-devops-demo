#!/bin/bash
# Update and install Nginx
# Use -qq for "quite quiet" to keep logs clean in Terraform
sudo apt-get update -y
sudo apt-get install nginx -y

# Start and Enable Nginx
sudo systemctl start nginx
sudo systemctl enable nginx

# Write the HTML file
# Note: Using 'tee' is great for handling permissions
echo "<h1>Terraform In One Shot (2026-01-06): Rupesh Dulal</h1>" | sudo tee /var/www/html/index.html
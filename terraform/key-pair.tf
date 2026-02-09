resource "aws_key_pair" "deployer" {
  public_key = file("/Users/rupeshdulal/Desktop/DEVOPS-FULL-COURSE/HELLO-WORLD/terraform/terra-key.pub")
  key_name   = "terra-key"
  tags = {
    Name = "terra-key"
  }
}
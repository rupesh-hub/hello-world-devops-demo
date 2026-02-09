resource "aws_instance" "compute" {
  ami             = var.ami
  instance_type   = var.instance-type
  key_name        = aws_key_pair.deployer.key_name
  security_groups = [aws_security_group.sg.name]

  user_data = file("install-nginx.sh")

  tags = {
    Name = "compute"
  }

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
  }
}
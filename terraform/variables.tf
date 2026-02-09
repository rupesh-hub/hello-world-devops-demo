variable "instance-type" {
  type        = string
  description = "Instance type"
}

variable "ami" {
  type        = string
  description = "Ubuntu AMI"
}

variable "region" {
  type        = string
  description = "Deployment region"
}
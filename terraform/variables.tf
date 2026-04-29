variable "project_name" {
  description = "Project name used for tagging and resource naming"
  type        = string
  default     = "cloud-cost-optimizer"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type for the ASG"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of EC2 instances in the ASG"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum number of EC2 instances in the ASG"
  type        = number
  default     = 5
}

variable "asg_desired_capacity" {
  description = "Desired number of EC2 instances in the ASG"
  type        = number
  default     = 2
}

variable "scale_out_cpu_threshold" {
  description = "CPU utilization percentage to trigger scale-out"
  type        = number
  default     = 70
}

variable "scale_in_cpu_threshold" {
  description = "CPU utilization percentage to trigger scale-in"
  type        = number
  default     = 30
}

variable "ssh_key_name" {
  description = "Name of an existing EC2 key pair for SSH access"
  type        = string
  default     = ""
}

variable "alert_email" {
  description = "Email address to receive SNS scaling and cost alerts"
  type        = string
  default     = ""
}

variable "idle_cpu_threshold" {
  description = "CPU% below which an instance is flagged idle by the cost optimizer"
  type        = number
  default     = 10
}

variable "idle_evaluation_hours" {
  description = "Hours of low CPU before flagging an instance as idle"
  type        = number
  default     = 24
}

variable "auto_stop_idle" {
  description = "If true, the cost optimizer Lambda will auto-stop idle instances. If false, it only reports."
  type        = bool
  default     = false
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "vpc_id" {
  description = "VPC id where Lambda will run"
  type        = string
  default     = "vpc-0f43c5e0dc5a650b1"
}

variable "vpc_cidr_block" {
  description = "CIDR block used in VPC to allow SG ingress (used for Redis access). Use VPC CIDR like 10.0.0.0/16"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnet_ids" {
  description = "Subnets for Lambda (private subnets inside the VPC)"
  type        = list(string)
  default     = [
    "subnet-09e4990bca2d47ea3",
    "subnet-0d85aae7f9998b616",
    "subnet-0fb0e79f2a9cfecce",
    "subnet-007a5abfe79207c0a"
  ]
}

variable "lambda_name" {
  description = "Name of the Lambda function"
  type        = string
  default     = "get-catalog"
}

variable "lambda_runtime" {
  description = "Lambda runtime"
  type        = string
  default     = "nodejs20.x"
}

variable "lambda_zip_path" {
  description = "Path to the zipped lambda artifact (relative to terraform folder)"
  type        = string
  default     = "../handler.zip"
}

variable "redis_host" {
  description = "Redis/ElastiCache endpoint (host)"
  type        = string
  default     = "my-redis-cluster.i7mwac.0001.use1.cache.amazonaws.com"
}

variable "redis_port" {
  description = "Redis port"
  type        = number
  default     = 6379
}

variable "region" {
  description = "Región AWS"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Ambiente de despliegue"
  type        = string
  default     = "dev"
}

variable "lambda_name" {
  description = "Nombre base de las Lambdas"
  type        = string
  default     = "catalog-lambda"
}

variable "upload_jar_file" {
  description = "Archivo JAR compilado de la Lambda que sube el CSV a S3"
  type        = string
  default     = "lambda-upload-catalog-1.0-SNAPSHOT.jar"
}

variable "process_jar_file" {
  description = "Archivo JAR compilado de la Lambda que procesa el CSV desde S3"
  type        = string
  default     = "lambda-process-catalog-1.0-SNAPSHOT.jar"
}

variable "lambda_security_group_id" {
  description = "ID del Security Group asociado a la Lambda"
  type        = string
}

variable "redis_endpoint" {
  description = "Endpoint del cluster Redis"
  type        = string
}

variable "redis_port" {
  description = "Puerto Redis"
  type        = number
  default     = 6379
}

variable "bucket_name" {
  description = "Nombre del bucket donde se almacenan los catálogos"
  type        = string
  default     = "catalog-bucket-23"
}

variable "vpc_id" {
  description = "ID de la VPC donde se ejecutan las Lambdas"
  type        = string
}

variable "route_table_ids" {
  description = "Lista de route tables asociadas a las subnets del VPC"
  type        = list(string)
}

############################################################
# 🔧 VARIABLES Y PROVEEDOR
############################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region
}

############################################################
# 🔐 IAM ROLE PARA LAMBDA
############################################################

resource "aws_iam_role" "lambda_exec_role" {
  name = "${var.lambda_name}-exec-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Action = "sts:AssumeRole",
        Effect = "Allow",
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "lambda_vpc_execution" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

############################################################
# 🧠 DATA SOURCE: API GATEWAY EXISTENTE
############################################################

data "aws_api_gateway_rest_api" "existing_api" {
  name = "catalog-api"
}

# ✅ Reutilizamos la ruta /catalog existente
data "aws_api_gateway_resource" "catalog_resource" {
  rest_api_id = data.aws_api_gateway_rest_api.existing_api.id
  path        = "/catalog"
}

############################################################
# ⚙️ LAMBDA FUNCTION
############################################################

resource "aws_lambda_function" "get_catalog" {
  function_name    = var.lambda_name
  filename         = var.lambda_zip_path
  handler          = "dist/handler.handler"
  runtime          = var.lambda_runtime
  role             = aws_iam_role.lambda_exec_role.arn
  source_code_hash = filebase64sha256("${path.module}/../handler.zip")

  environment {
    variables = {
      REDIS_HOST = var.redis_host
      REDIS_PORT = tostring(var.redis_port)
    }
  }

  vpc_config {
    subnet_ids         = var.subnet_ids
    security_group_ids = [aws_security_group.lambda_sg.id]
  }
}

############################################################
# 🧱 SECURITY GROUP
############################################################

resource "aws_security_group" "lambda_sg" {
  name        = "${var.lambda_name}-sg"
  description = "Security group for Lambda ${var.lambda_name}"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = var.redis_port
    to_port     = var.redis_port
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr_block]
    description = "Allow Lambda to connect to Redis"
  }
}

############################################################
# 🌐 API GATEWAY CONFIGURACIÓN EXISTENTE
############################################################

# ✅ Método GET (usando data)
resource "aws_api_gateway_method" "get_method" {
  rest_api_id   = data.aws_api_gateway_rest_api.existing_api.id
  resource_id   = data.aws_api_gateway_resource.catalog_resource.id
  http_method   = "GET"
  authorization = "NONE"
}

# ✅ Integración Lambda con método GET
resource "aws_api_gateway_integration" "lambda_integration" {
  rest_api_id             = data.aws_api_gateway_rest_api.existing_api.id
  resource_id             = data.aws_api_gateway_resource.catalog_resource.id
  http_method             = aws_api_gateway_method.get_method.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.get_catalog.invoke_arn
}

# ✅ Permitir a API Gateway invocar la Lambda
resource "aws_lambda_permission" "apigw_invoke" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.get_catalog.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${data.aws_api_gateway_rest_api.existing_api.execution_arn}/*/*"
}

############################################################
# 🚀 DEPLOYMENT EXISTENTE
############################################################

resource "aws_api_gateway_deployment" "deployment" {
  depends_on  = [aws_api_gateway_integration.lambda_integration]
  rest_api_id = data.aws_api_gateway_rest_api.existing_api.id

  triggers = {
    redeployment = timestamp()
  }

  lifecycle {
  create_before_destroy = true
  ignore_changes = [triggers]
}

}

resource "aws_api_gateway_stage" "prod" {
  rest_api_id   = data.aws_api_gateway_rest_api.existing_api.id
  deployment_id = aws_api_gateway_deployment.deployment.id
  stage_name    = "prod"
}

############################################################
# 📤 OUTPUTS
############################################################

output "lambda_name" {
  value = aws_lambda_function.get_catalog.function_name
}

output "api_invoke_url" {
  value = "https://${data.aws_api_gateway_rest_api.existing_api.id}.execute-api.${var.region}.amazonaws.com/prod/catalog"
}

resource "aws_cloudwatch_log_group" "lambda_logs" {
  name              = "/aws/lambda/${var.lambda_name}"
  retention_in_days = 14   # 🔁 Retiene logs por 14 días (ajústalo si quieres)
}

# ✅ Nuevo output para ver el grupo de logs
output "cloudwatch_log_group" {
  value = aws_cloudwatch_log_group.lambda_logs.name
}

resource "aws_security_group_rule" "allow_lambda_to_redis" {
  type                     = "ingress"
  from_port                = 6379
  to_port                  = 6379
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.lambda_sg.id
  security_group_id        = data.aws_security_group.redis_sg.id
  description              = "Allow Lambda to connect to Redis"
}

# Obtiene el SG del clúster Redis ya existente
data "aws_security_group" "redis_sg" {
  filter {
    name   = "group-name"
    values = ["my-redis-cluster-sg"] # 🔁 pon aquí el nombre real del SG de tu Redis
  }

  vpc_id = var.vpc_id
}

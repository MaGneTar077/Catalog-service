#S3 Bucket
resource "aws_s3_bucket" "catalog_bucket" {
  bucket = var.bucket_name

  tags = {
    Name        = var.bucket_name
    Environment = var.environment
  }
}


#IAM
resource "aws_iam_role" "lambda_role" {
  name               = "${var.lambda_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
}

resource "aws_iam_role_policy" "lambda_policy" {
  name   = "${var.lambda_name}-policy"
  role   = aws_iam_role.lambda_role.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}


#UploadCatalog
resource "aws_lambda_function" "upload_catalog_lambda" {
  function_name = "${var.lambda_name}-upload"
  filename      = abspath("${path.module}/../lambda-upload-catalog/target/${var.upload_jar_file}")
  handler       = "org.example.UploadCatalogHandler::handleRequest"
  runtime       = "java17"
  memory_size   = 1024
  timeout       = 30
  role          = aws_iam_role.lambda_role.arn
  source_code_hash = filebase64sha256(abspath("${path.module}/../lambda-upload-catalog/target/${var.upload_jar_file}"))

  environment {
    variables = {
      CATALOG_BUCKET = var.bucket_name
    }
  }

  tags = {
    Name        = "LambdaUploadCatalog"
    Environment = var.environment
  }

  depends_on = [aws_s3_bucket.catalog_bucket]
}


#ProcessCatalog
resource "aws_lambda_function" "process_catalog_lambda" {
  function_name = "${var.lambda_name}-process"
  filename      = abspath("${path.module}/../lambda-process-catalog/target/${var.process_jar_file}")
  handler       = "org.example.ProcessCatalogHandler::handleRequest"
  runtime       = "java17"
  memory_size   = 3008
  timeout       = 900
  role          = aws_iam_role.lambda_role.arn
  source_code_hash = filebase64sha256(abspath("${path.module}/../lambda-process-catalog/target/${var.process_jar_file}"))

  vpc_config {
    security_group_ids = [var.lambda_security_group_id]
    subnet_ids         = ["subnet-09e4990bca2d47ea3", "subnet-0fb0e79f2a9cfecce"]
  }

  environment {
    variables = {
      REDIS_HOST = var.redis_endpoint
      REDIS_PORT = tostring(var.redis_port)
    }
  }

  tags = {
    Name        = "LambdaProcessCatalog"
    Environment = var.environment
  }

  depends_on = [
    aws_s3_bucket.catalog_bucket,
    aws_vpc_endpoint.s3_endpoint
  ]
}

#S3 Trigger
resource "aws_s3_bucket_notification" "s3_trigger" {
  bucket = aws_s3_bucket.catalog_bucket.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.process_catalog_lambda.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [
    aws_lambda_permission.allow_s3_invoke,
    aws_lambda_function.process_catalog_lambda
  ]
}

resource "aws_lambda_permission" "allow_s3_invoke" {
  statement_id  = "AllowS3InvokeProcessLambda"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.process_catalog_lambda.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.catalog_bucket.arn
}


#API Gateway
resource "aws_api_gateway_rest_api" "catalog_api" {
  name        = "catalog-api"
  description = "API para gestión de catálogos"
}

resource "aws_api_gateway_resource" "upload_resource" {
  rest_api_id = aws_api_gateway_rest_api.catalog_api.id
  parent_id   = aws_api_gateway_rest_api.catalog_api.root_resource_id
  path_part   = "catalog"
}

resource "aws_api_gateway_method" "upload_method" {
  rest_api_id   = aws_api_gateway_rest_api.catalog_api.id
  resource_id   = aws_api_gateway_resource.upload_resource.id
  http_method   = "POST"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "upload_integration" {
  rest_api_id             = aws_api_gateway_rest_api.catalog_api.id
  resource_id             = aws_api_gateway_resource.upload_resource.id
  http_method             = aws_api_gateway_method.upload_method.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.upload_catalog_lambda.invoke_arn
}

resource "aws_lambda_permission" "allow_apigw_invoke" {
  statement_id  = "AllowCatalogAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.upload_catalog_lambda.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "arn:aws:execute-api:${var.region}:${data.aws_caller_identity.current.account_id}:${aws_api_gateway_rest_api.catalog_api.id}/*/POST/catalog"
}

resource "aws_api_gateway_deployment" "catalog_deployment" {
  rest_api_id = aws_api_gateway_rest_api.catalog_api.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_integration.upload_integration.id,
      aws_api_gateway_method.upload_method.id
    ]))
  }

  depends_on = [aws_api_gateway_integration.upload_integration]
}

resource "aws_api_gateway_stage" "catalog_stage" {
  rest_api_id   = aws_api_gateway_rest_api.catalog_api.id
  deployment_id = aws_api_gateway_deployment.catalog_deployment.id
  stage_name    = "catalog"
}

#S3 VPC Endpoint
resource "aws_vpc_endpoint" "s3_endpoint" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = var.route_table_ids

  tags = {
    Name        = "s3-endpoint"
    Environment = var.environment
  }
}

#   Outputs
output "api_endpoint" {
  description = "Endpoint para subir el CSV"
  value       = "https://${aws_api_gateway_rest_api.catalog_api.id}.execute-api.${var.region}.amazonaws.com/catalog/catalog"
}

output "s3_bucket_name" {
  value = aws_s3_bucket.catalog_bucket.bucket
}

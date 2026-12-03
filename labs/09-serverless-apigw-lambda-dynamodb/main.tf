data "aws_caller_identity" "current" {}

locals {
  name_prefix   = "${var.project_name}-${var.environment}"
  account_id    = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
  function_name = "${local.name_prefix}-orders-service"
}

# =============================================================================
# 1. Dedicated Serverless KMS CMK (Auto-Rotation Enabled)
# =============================================================================
data "aws_iam_policy_document" "serverless_cmk_policy" {
  statement {
    sid    = "EnableAccountRootAdministration"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "kms:Create*",
      "kms:Describe*",
      "kms:Enable*",
      "kms:List*",
      "kms:Put*",
      "kms:Update*",
      "kms:Revoke*",
      "kms:Disable*",
      "kms:Get*",
      "kms:Delete*",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "AllowDynamoDBAndLogsCrypto"
    effect = "Allow"

    principals {
      type = "Service"
      identifiers = [
        "dynamodb.amazonaws.com",
        "logs.${var.aws_region}.amazonaws.com"
      ]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:CreateGrant",
      "kms:DescribeKey"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_kms_key" "serverless" {
  description             = "Dedicated CMK for ${local.name_prefix} DynamoDB orders table and API logs"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.serverless_cmk_policy.json
}

# =============================================================================
# 2. Hardened Amazon DynamoDB Table (On-Demand, KMS CMK, Point-in-Time Recovery)
# =============================================================================
resource "aws_dynamodb_table" "orders" {
  name         = "${local.name_prefix}-orders"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.serverless.arn
  }

  tags = {
    Name = "${local.name_prefix}-orders-table"
  }
}

# =============================================================================
# 3. Python 3.12 Orders Lambda (X-Ray Active Tracing + Least Privilege)
# =============================================================================
resource "aws_cloudwatch_log_group" "orders_lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.serverless.arn
}

data "archive_file" "orders_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/orders_handler.py"
  output_path = "${path.module}/.terraform/orders_handler.zip"
}

resource "aws_lambda_function" "orders" {
  function_name    = local.function_name
  description      = "Serverless REST handler storing and reading orders in KMS DynamoDB"
  role             = aws_iam_role.orders_lambda.arn
  handler          = "orders_handler.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.orders_zip.output_path
  source_code_hash = data.archive_file.orders_zip.output_base64sha256
  timeout          = 15
  memory_size      = 128
  kms_key_arn      = aws_kms_key.serverless.arn

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.orders.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.orders_lambda]
}

# =============================================================================
# 4. Hardened Amazon API Gateway REST API (X-Ray + KMS Access Logging)
# =============================================================================
resource "aws_cloudwatch_log_group" "apigw_access" {
  name              = "/aws/apigateway/${local.name_prefix}-orders-api"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.serverless.arn
}

resource "aws_api_gateway_rest_api" "orders" {
  name        = "${local.name_prefix}-orders-api"
  description = "Hardened Serverless Orders REST API"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

resource "aws_api_gateway_resource" "orders" {
  rest_api_id = aws_api_gateway_rest_api.orders.id
  parent_id   = aws_api_gateway_rest_api.orders.root_resource_id
  path_part   = "orders"
}

resource "aws_api_gateway_method" "orders_get" {
  rest_api_id      = aws_api_gateway_rest_api.orders.id
  resource_id      = aws_api_gateway_resource.orders.id
  http_method      = "GET"
  authorization    = "NONE"
  api_key_required = false
}

resource "aws_api_gateway_method" "orders_post" {
  rest_api_id      = aws_api_gateway_rest_api.orders.id
  resource_id      = aws_api_gateway_resource.orders.id
  http_method      = "POST"
  authorization    = "NONE"
  api_key_required = false
}

resource "aws_api_gateway_integration" "orders_get" {
  rest_api_id             = aws_api_gateway_rest_api.orders.id
  resource_id             = aws_api_gateway_resource.orders.id
  http_method             = aws_api_gateway_method.orders_get.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.orders.invoke_arn
}

resource "aws_api_gateway_integration" "orders_post" {
  rest_api_id             = aws_api_gateway_rest_api.orders.id
  resource_id             = aws_api_gateway_resource.orders.id
  http_method             = aws_api_gateway_method.orders_post.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.orders.invoke_arn
}

resource "aws_api_gateway_deployment" "orders" {
  rest_api_id = aws_api_gateway_rest_api.orders.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.orders.id,
      aws_api_gateway_method.orders_get.id,
      aws_api_gateway_method.orders_post.id,
      aws_api_gateway_integration.orders_get.id,
      aws_api_gateway_integration.orders_post.id,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_stage" "v1" {
  deployment_id        = aws_api_gateway_deployment.orders.id
  rest_api_id          = aws_api_gateway_rest_api.orders.id
  stage_name           = "v1"
  xray_tracing_enabled = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.apigw_access.arn
    format = jsonencode({
      requestId  = "$context.requestId"
      ip         = "$context.identity.sourceIp"
      httpMethod = "$context.httpMethod"
      status     = "$context.status"
    })
  }
}

resource "aws_lambda_permission" "allow_apigw" {
  statement_id  = "AllowExecutionFromAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.orders.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.orders.execution_arn}/*/*"
}

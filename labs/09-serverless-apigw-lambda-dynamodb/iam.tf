data "aws_iam_policy_document" "lambda_assume" {
  statement {
    sid     = "AllowLambdaServiceAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "orders_lambda" {
  name               = "${local.name_prefix}-orders-lambda-role"
  description        = "Least-privilege role allowing Orders Lambda to access only its DynamoDB table"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

data "aws_iam_policy_document" "orders_lambda_policy" {
  statement {
    sid    = "ReadWriteSingleDynamoDBTable"
    effect = "Allow"

    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:Scan"
    ]

    resources = [aws_dynamodb_table.orders.arn]
  }

  statement {
    sid    = "UseServerlessKMSKeyForDynamoDB"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]

    resources = [aws_kms_key.serverless.arn]
  }

  statement {
    sid    = "WriteLambdaLogsAndXRayTraces"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords"
    ]

    resources = [
      "${aws_cloudwatch_log_group.orders_lambda.arn}:*",
      "arn:aws:xray:${var.aws_region}:${local.account_id}:*"
    ]
  }
}

resource "aws_iam_policy" "orders_lambda" {
  name        = "${local.name_prefix}-orders-lambda-policy"
  description = "Least-privilege DynamoDB, KMS, and logging policy for Orders Lambda"
  policy      = data.aws_iam_policy_document.orders_lambda_policy.json
}

resource "aws_iam_role_policy_attachment" "orders_lambda" {
  role       = aws_iam_role.orders_lambda.name
  policy_arn = aws_iam_policy.orders_lambda.arn
}

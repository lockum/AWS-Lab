output "rest_api_id" {
  description = "ID of the deployed API Gateway REST API."
  value       = aws_api_gateway_rest_api.orders.id
}

output "localstack_orders_url" {
  description = "Live HTTP endpoint URL for testing POST and GET /orders in LocalStack."
  value       = "${var.localstack_endpoint}/restapis/${aws_api_gateway_rest_api.orders.id}/${aws_api_gateway_stage.v1.stage_name}/_user_request_/orders"
}

output "dynamodb_table_name" {
  description = "Name of the KMS-encrypted DynamoDB table with Point-in-Time Recovery."
  value       = aws_dynamodb_table.orders.name
}

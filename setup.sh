#!/bin/bash

# ==========================================================
# OrgIQ AWS Setup Script
# Deploy DynamoDB, Lambdas, API Gateway, EventBridge, S3 etc
# ==========================================================

# Configuration Variables
REGION="us-east-1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ROLE_NAME="OrgIQLambdaRole"
AGGREGATOR_LAMBDA="OrgIQAggregator"
ORGCHART_LAMBDA="OrgIQOrgChart"
EMPLOYEES_TABLE="OrgIQ-Employees"
ANALYTICS_TABLE="OrgIQ-Analytics"
S3_BUCKET="orgiq-dashboard-frontend-$(date +%s)"
COGNITO_POOL="OrgIQ-Admins"

echo "🚀 Starting OrgIQ Infrastructure Setup..."

# 1. IAM Role for Lambda Functions
echo "=> Creating IAM Role for Lambda..."
aws iam create-role --role-name $ROLE_NAME \
    --assume-role-policy-document '{"Version": "2012-10-17","Statement": [{"Effect": "Allow","Principal": {"Service": "lambda.amazonaws.com"},"Action": "sts:AssumeRole"}]}' \
    || echo "Role already exists."

aws iam attach-role-policy --role-name $ROLE_NAME \
    --policy-arn arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess

aws iam attach-role-policy --role-name $ROLE_NAME \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

# Wait for role to propagate
sleep 5

# 2. DynamoDB Tables
echo "=> Creating DynamoDB Tables..."
aws dynamodb create-table \
    --table-name $EMPLOYEES_TABLE \
    --attribute-definitions AttributeName=employee_id,AttributeType=S \
    --key-schema AttributeName=employee_id,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST || echo "Employees Table exists."

aws dynamodb create-table \
    --table-name $ANALYTICS_TABLE \
    --attribute-definitions AttributeName=metric_name,AttributeType=S AttributeName=date,AttributeType=S \
    --key-schema AttributeName=metric_name,KeyType=HASH AttributeName=date,KeyType=RANGE \
    --billing-mode PAY_PER_REQUEST || echo "Analytics Table exists."

sleep 5

# Wait for tables to be active
aws dynamodb wait table-exists --table-name $EMPLOYEES_TABLE
aws dynamodb wait table-exists --table-name $ANALYTICS_TABLE

# 3. Zip and Deploy Lambda Functions
echo "=> Deploying Lambda Functions..."
# Package Aggregator
zip -j aggregator.zip lambda/aggregator.py
aws lambda create-function \
    --function-name $AGGREGATOR_LAMBDA \
    --runtime python3.9 \
    --role arn:aws:iam::$ACCOUNT_ID:role/$ROLE_NAME \
    --handler aggregator.lambda_handler \
    --zip-file fileb://aggregator.zip \
    --environment Variables="{EMPLOYEES_TABLE=$EMPLOYEES_TABLE,ANALYTICS_TABLE=$ANALYTICS_TABLE}" \
    --timeout 30 || aws lambda update-function-code --function-name $AGGREGATOR_LAMBDA --zip-file fileb://aggregator.zip

# Package OrgChart
zip -j orgchart.zip lambda/orgchart.py
aws lambda create-function \
    --function-name $ORGCHART_LAMBDA \
    --runtime python3.9 \
    --role arn:aws:iam::$ACCOUNT_ID:role/$ROLE_NAME \
    --handler orgchart.lambda_handler \
    --zip-file fileb://orgchart.zip \
    --environment Variables="{EMPLOYEES_TABLE=$EMPLOYEES_TABLE}" \
    --timeout 15 || aws lambda update-function-code --function-name $ORGCHART_LAMBDA --zip-file fileb://orgchart.zip

# 4. EventBridge Schedule for Aggregator
echo "=> Configuring EventBridge Daily Run for Aggregator..."
aws events put-rule --name "OrgIQDailyAgg" --schedule-expression "rate(1 day)"
aws lambda add-permission --function-name $AGGREGATOR_LAMBDA --statement-id EventBridgeInvoke --action "lambda:InvokeFunction" --principal events.amazonaws.com --source-arn arn:aws:events:$REGION:$ACCOUNT_ID:rule/OrgIQDailyAgg || echo "Permission exists"
aws events put-targets --rule "OrgIQDailyAgg" --targets "Id"="1","Arn"="arn:aws:lambda:$REGION:$ACCOUNT_ID:function:$AGGREGATOR_LAMBDA"

# 5. API Gateway for OrgChart
echo "=> Setting up API Gateway for Live Org Chart (HTTP API)..."
API_ID=$(aws apigatewayv2 create-api --name "OrgIQ-API" --protocol-type HTTP --query "ApiId" --output text)
aws lambda add-permission --function-name $ORGCHART_LAMBDA --statement-id ApiGatewayInvoke --action "lambda:InvokeFunction" --principal apigateway.amazonaws.com || echo "Permission exists"

INTEGRATION_ID=$(aws apigatewayv2 create-integration --api-id $API_ID \
    --integration-type AWS_PROXY \
    --integration-uri arn:aws:lambda:$REGION:$ACCOUNT_ID:function:$ORGCHART_LAMBDA \
    --payload-format-version 2.0 --query "IntegrationId" --output text)

aws apigatewayv2 create-route --api-id $API_ID --route-key "GET /orgchart" --target "integrations/$INTEGRATION_ID"
aws apigatewayv2 create-stage --api-id $API_ID --stage-name "v1" --auto-deploy

API_URL="https://$API_ID.execute-api.$REGION.amazonaws.com/v1/orgchart"
echo "API Gateway URL: $API_URL"

# 6. S3 Bucket for Frontend Hosting
echo "=> Setting up S3 Hosting..."
aws s3 mb s3://$S3_BUCKET
aws s3 website s3://$S3_BUCKET/ --index-document index.html
aws s3api put-bucket-policy --bucket $S3_BUCKET --policy "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"PublicReadGetObject\",\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":[\"s3:GetObject\"],\"Resource\":[\"arn:aws:s3:::$S3_BUCKET/*\"]}]}" || echo "You may need to disable block public access first."

echo "Uploading Frontend to S3..."
# Ensure frontend files have the correct API URL injected
sed -i "s|YOUR_API_GATEWAY_URL|$API_URL|g" frontend/app.js
aws s3 cp frontend/ s3://$S3_BUCKET/ --recursive

# 7. Cognito Setup
echo "=> Setting up Cognito User Pool..."
POOL_ID=$(aws cognito-idp create-user-pool --pool-name $COGNITO_POOL --query 'UserPool.Id' --output text)
CLIENT_ID=$(aws cognito-idp create-user-pool-client --user-pool-id $POOL_ID --client-name "OrgIQ-Web" --query 'UserPoolClient.ClientId' --output text)

echo "Cognito Pool ID: $POOL_ID"
echo "Cognito Client ID: $CLIENT_ID"

# 8. Seed Dummy Data
echo "=> Seeding DynamoDB with Mock Employee Data..."
# Require boto3
pip install boto3 || echo "Warning: boto3 needed to run python script."
python scripts/seed_data.py

echo "✅ Setup Complete!"
echo "Dashboard available at: http://$S3_BUCKET.s3-website-$REGION.amazonaws.com"

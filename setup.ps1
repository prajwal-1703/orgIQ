# OrgIQ AWS Setup Script (PowerShell BOM Fix)
# Deploy DynamoDB, Lambdas, API Gateway, EventBridge, S3 etc

# 0. Set Execution Policy for the session
$ErrorActionPreference = "Stop"

# Clear any lingering environment variables that might cause ExpiredToken error
Write-Host "🧹 Clearing temporary AWS environment tokens..." -ForegroundColor Gray
$env:AWS_ACCESS_KEY_ID = $null
$env:AWS_SECRET_ACCESS_KEY = $null
$env:AWS_SESSION_TOKEN = $null
$env:AWS_SECURITY_TOKEN = $null

# Configuration Variables
$REGION = "ap-south-1" 
$ACCOUNT_ID = (aws sts get-caller-identity --query Account --output text)
$ROLE_NAME = "OrgIQLambdaRole"
$AGGREGATOR_LAMBDA = "OrgIQAggregator"
$ORGCHART_LAMBDA = "OrgIQOrgChart"
$EMPLOYEES_TABLE = "OrgIQ-Employees"
$ANALYTICS_TABLE = "OrgIQ-Analytics"
$S3_BUCKET = "orgiq-dashboard-frontend-$([DateTimeOffset]::Now.ToUnixTimeSeconds())"

Write-Host "`n🚀 Starting OrgIQ Infrastructure Setup in $REGION..." -ForegroundColor Cyan

# 1. IAM Role for Lambda Functions
Write-Host "=> Creating IAM Role for Lambda..." -ForegroundColor Yellow
$TrustPolicy = '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
# Save as ASCII to avoid BOM issues in PowerShell 5.1
$TrustPolicy | Set-Content -Path "trust_policy.json" -Encoding Ascii

try {
    aws iam create-role --role-name $ROLE_NAME --assume-role-policy-document file://trust_policy.json --region $REGION
} catch {
    Write-Host "Role might already exist, continuing..." -ForegroundColor Gray
}
if (Test-Path "trust_policy.json") { Remove-Item "trust_policy.json" }

aws iam attach-role-policy --role-name $ROLE_NAME --policy-arn arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess --region $REGION
aws iam attach-role-policy --role-name $ROLE_NAME --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole --region $REGION

Write-Host "Waiting for role to propagate (10s)..."
Start-Sleep -Seconds 10

# 2. DynamoDB Tables
Write-Host "=> Creating DynamoDB Tables..." -ForegroundColor Yellow
try {
    aws dynamodb create-table --region $REGION `
        --table-name $EMPLOYEES_TABLE `
        --attribute-definitions AttributeName=employee_id,AttributeType=S `
        --key-schema AttributeName=employee_id,KeyType=HASH `
        --billing-mode PAY_PER_REQUEST
} catch { Write-Host "Employees Table already exists." }

try {
    aws dynamodb create-table --region $REGION `
        --table-name $ANALYTICS_TABLE `
        --attribute-definitions AttributeName=metric_name,AttributeType=S AttributeName=date,AttributeType=S `
        --key-schema AttributeName=metric_name,KeyType=HASH AttributeName=date,KeyType=RANGE `
        --billing-mode PAY_PER_REQUEST
} catch { Write-Host "Analytics Table already exists." }

Write-Host "Waiting for tables to be active..."
aws dynamodb wait table-exists --table-name $EMPLOYEES_TABLE --region $REGION
aws dynamodb wait table-exists --table-name $ANALYTICS_TABLE --region $REGION

# 3. Zip and Deploy Lambda Functions
Write-Host "=> Deploying Lambda Functions..." -ForegroundColor Yellow

# Package Aggregator
if (Test-Path aggregator.zip) { Remove-Item aggregator.zip }
Compress-Archive -Path lambda/aggregator.py -DestinationPath aggregator.zip
try {
    aws lambda create-function --region $REGION `
        --function-name $AGGREGATOR_LAMBDA `
        --runtime python3.9 `
        --role "arn:aws:iam::${ACCOUNT_ID}:role/$ROLE_NAME" `
        --handler aggregator.lambda_handler `
        --zip-file fileb://aggregator.zip `
        --environment Variables="{EMPLOYEES_TABLE=$EMPLOYEES_TABLE,ANALYTICS_TABLE=$ANALYTICS_TABLE}" `
        --timeout 30 2>$null
} catch {}
aws lambda update-function-code --region $REGION --function-name $AGGREGATOR_LAMBDA --zip-file fileb://aggregator.zip > $null

# Package OrgChart
if (Test-Path orgchart.zip) { Remove-Item orgchart.zip }
Compress-Archive -Path lambda/orgchart.py -DestinationPath orgchart.zip
try {
    aws lambda create-function --region $REGION `
        --function-name $ORGCHART_LAMBDA `
        --runtime python3.9 `
        --role "arn:aws:iam::${ACCOUNT_ID}:role/$ROLE_NAME" `
        --handler orgchart.lambda_handler `
        --zip-file fileb://orgchart.zip `
        --environment Variables="{EMPLOYEES_TABLE=$EMPLOYEES_TABLE}" `
        --timeout 15 2>$null
} catch {}
aws lambda update-function-code --region $REGION --function-name $ORGCHART_LAMBDA --zip-file fileb://orgchart.zip > $null


# 4. EventBridge Schedule for Aggregator
Write-Host "=> Configuring EventBridge Daily Run..." -ForegroundColor Yellow
aws events put-rule --name "OrgIQDailyAgg" --schedule-expression "rate(1 day)" --region $REGION
try {
    aws lambda add-permission --region $REGION --function-name $AGGREGATOR_LAMBDA --statement-id EventBridgeInvoke --action "lambda:InvokeFunction" --principal events.amazonaws.com --source-arn "arn:aws:events:${REGION}:${ACCOUNT_ID}:rule/OrgIQDailyAgg"
} catch { Write-Host "Permission already exists" }

$TargetJson = '[{"Id":"1","Arn":"arn:aws:lambda:' + $REGION + ':' + $ACCOUNT_ID + ':function:' + $AGGREGATOR_LAMBDA + '"}]'
$TargetJson | Set-Content -Path "targets.json" -Encoding Ascii
aws events put-targets --rule "OrgIQDailyAgg" --targets file://targets.json --region $REGION
if (Test-Path "targets.json") { Remove-Item "targets.json" }

# 5. API Gateway for OrgChart
Write-Host "=> Setting up API Gateway (HTTP API)..." -ForegroundColor Yellow
$API_ID = (aws apigatewayv2 create-api --name "OrgIQ-API" --protocol-type HTTP --query "ApiId" --output text --region $REGION)
try {
    aws lambda add-permission --region $REGION --function-name $ORGCHART_LAMBDA --statement-id ApiGatewayInvoke --action "lambda:InvokeFunction" --principal apigateway.amazonaws.com
} catch { Write-Host "Permission already exists" }

$INTEGRATION_ID = (aws apigatewayv2 create-integration --region $REGION --api-id $API_ID `
    --integration-type AWS_PROXY `
    --integration-uri "arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:$ORGCHART_LAMBDA" `
    --payload-format-version 2.0 --query "IntegrationId" --output text)

aws apigatewayv2 create-route --api-id $API_ID --route-key "GET /orgchart" --target "integrations/$INTEGRATION_ID" --region $REGION
aws apigatewayv2 create-stage --api-id $API_ID --stage-name "v1" --auto-deploy --region $REGION

$API_URL = "https://$API_ID.execute-api.$REGION.amazonaws.com/v1/orgchart"
Write-Host "API Gateway URL: $API_URL" -ForegroundColor Green

# 6. S3 Bucket for Frontend Hosting
Write-Host "=> Setting up S3 Hosting..." -ForegroundColor Yellow
aws s3 mb "s3://$S3_BUCKET" --region $REGION
aws s3 website "s3://$S3_BUCKET/" --index-document index.html --region $REGION

# Disable Block Public Access for this bucket to allow the policy
aws s3api put-public-access-block --bucket $S3_BUCKET --public-access-block-configuration "BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false" --region $REGION

$S3Policy = '{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "PublicReadGetObject",
            "Effect": "Allow",
            "Principal": "*",
            "Action": "s3:GetObject",
            "Resource": "arn:aws:s3:::' + $S3_BUCKET + '/*"
        }
    ]
}'
$S3Policy | Set-Content -Path "s3_policy.json" -Encoding Ascii
aws s3api put-bucket-policy --bucket $S3_BUCKET --policy file://s3_policy.json --region $REGION
if (Test-Path "s3_policy.json") { Remove-Item "s3_policy.json" }

Write-Host "Uploading Frontend to S3..." -ForegroundColor Yellow
# Inject API URL into app.js - using Ascii for safety, ensure no special chars are in API_URL
(Get-Content frontend/app.js) -replace 'const API_URL = ".*";', "const API_URL = `"$API_URL`";" | Set-Content frontend/app.js -Encoding Ascii
aws s3 cp frontend/ "s3://$S3_BUCKET/" --recursive --region $REGION

# 7. Seed Dummy Data
Write-Host "=> Seeding DynamoDB with Mock Employee Data..." -ForegroundColor Yellow
python scripts/seed_data.py

Write-Host "`n✅ Setup Complete!" -ForegroundColor Green
Write-Host "Dashboard available at: http://$S3_BUCKET.s3-website.$REGION.amazonaws.com" -ForegroundColor Green

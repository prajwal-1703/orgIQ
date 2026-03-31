# OrgIQ Cleanup Script - Wipes all project resources from AWS
$ErrorActionPreference = "Continue" # Continue on error for missing resources
$REGION = "ap-south-1"

Write-Host "🧼 Starting OrgIQ Project Cleanup..." -ForegroundColor Cyan

# 1. S3 Buckets (Finds all buckets starting with orgiq-dashboard-frontend-)
Write-Host "=> Deleting S3 Buckets..." -ForegroundColor Yellow
$Buckets = (aws s3 ls | Select-String "orgiq-dashboard-frontend-")
foreach ($Line in $Buckets) {
    if ($Line -match "orgiq-dashboard-frontend-\d+") {
        $BucketName = $matches[0]
        Write-Host "Removing bucket: $BucketName"
        aws s3 rb "s3://$BucketName" --force --region $REGION
    }
}

# 2. API Gateway
Write-Host "=> Deleting API Gateway..." -ForegroundColor Yellow
$Apis = (aws apigatewayv2 get-apis --query "Items[?Name=='OrgIQ-API'].ApiId" --output text --region $REGION)
if ($Apis) {
    foreach ($ApiId in $Apis.Split(" ")) {
        aws apigatewayv2 delete-api --api-id $ApiId --region $REGION
    }
}

# 3. Lambda Functions
Write-Host "=> Deleting Lambda Functions..." -ForegroundColor Yellow
aws lambda delete-function --function-name "OrgIQAggregator" --region $REGION
aws lambda delete-function --function-name "OrgIQOrgChart" --region $REGION

# 4. EventBridge
Write-Host "=> Deleting EventBridge Rules..." -ForegroundColor Yellow
aws events remove-targets --rule "OrgIQDailyAgg" --ids "1" --region $REGION
aws events delete-rule --name "OrgIQDailyAgg" --region $REGION

# 5. DynamoDB Tables
Write-Host "=> Deleting DynamoDB Tables..." -ForegroundColor Yellow
aws dynamodb delete-table --table-name "OrgIQ-Employees" --region $REGION
aws dynamodb delete-table --table-name "OrgIQ-Analytics" --region $REGION

# 6. IAM Role & Policies
Write-Host "=> Removing IAM Roles..." -ForegroundColor Yellow
aws iam detach-role-policy --role-name "OrgIQLambdaRole" --policy-arn "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess"
aws iam detach-role-policy --role-name "OrgIQLambdaRole" --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
aws iam delete-role --role-name "OrgIQLambdaRole"

Write-Host "✅ Cleanup Complete! Your account is ready for a fresh install." -ForegroundColor Green

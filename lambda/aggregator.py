import json
import boto3
import os
from datetime import datetime
from decimal import Decimal

# Initialize boto3 clients
dynamodb = boto3.resource('dynamodb')

EMPLOYEES_TABLE = os.environ.get('EMPLOYEES_TABLE', 'OrgIQ-Employees')
ANALYTICS_TABLE = os.environ.get('ANALYTICS_TABLE', 'OrgIQ-Analytics')

def calculate_attrition_risk(employee):
    """
    Attrition Risk Formula (0-100):
    Inputs:
    - performance_score (0-100): Higher is better. Weight: 40% (Inverse: 100 - score)
    - leave_days_taken (0-30): Very low or very high indicates risk. Weight: 30%
    - tenure_months: Lower tenure < 12 months increases risk. Weight: 30%
    """
    performance = float(employee.get('performance_score', 80))
    leave_days = float(employee.get('leave_days_taken', 15))
    tenure = float(employee.get('tenure_months', 24))

    # Performance component: 0 to 40 (Lower performance increases risk)
    perf_component = ((100 - performance) / 100.0) * 40.0

    # Leave component: Risk increases if they take too little leave (burnout) or too much (disengaged)
    # Optimal leave assumed around 15 days out of 30.
    leave_variance = abs(leave_days - 15)
    leave_component = (leave_variance / 15.0) * 30.0

    # Tenure component: High risk in first 12 months, dropping significantly afterwards.
    if tenure <= 12:
         tenure_component = ((12 - tenure) / 12.0) * 30.0
    elif tenure >= 60:
         tenure_component = 0  # Very stable
    else:
         tenure_component = 10.0 # Standard low risk for mid-tenure

    total_risk = min(100.0, max(0.0, perf_component + leave_component + tenure_component))
    return round(total_risk, 2)

def lambda_handler(event, context):
    emp_table = dynamodb.Table(EMPLOYEES_TABLE)
    analytics_table = dynamodb.Table(ANALYTICS_TABLE)
    
    # 1. Fetch all employees
    response = emp_table.scan()
    employees = response.get('Items', [])
    while 'LastEvaluatedKey' in response:
        response = emp_table.scan(ExclusiveStartKey=response['LastEvaluatedKey'])
        employees.extend(response.get('Items', []))

    date_str = datetime.now().strftime('%Y-%m')
    
    # Metrics aggregators
    headcount_by_dept = {}
    leave_by_dept = {} # Total leave taken, total leave quota
    attrition_table = []
    
    for emp in employees:
        dept = emp.get('department', 'Unknown')
        
        # Headcount
        headcount_by_dept[dept] = headcount_by_dept.get(dept, 0) + 1
        
        # Leave
        if dept not in leave_by_dept:
            leave_by_dept[dept] = {'taken': 0, 'quota': 0}
        leave_by_dept[dept]['taken'] += int(emp.get('leave_days_taken', 0))
        leave_by_dept[dept]['quota'] += int(emp.get('leave_quota', 30))
        
        # Attrition Risk
        risk_score = calculate_attrition_risk(emp)
        attrition_table.append({
            'employee_id': emp['employee_id'],
            'name': emp.get('name', 'Unknown'),
            'department': dept,
            'role': emp.get('role', 'Employee'),
            'risk_score': Decimal(str(risk_score)),
            'factors': {
                'performance': Decimal(str(emp.get('performance_score', 0))),
                'leave_taken': Decimal(str(emp.get('leave_days_taken', 0))),
                'tenure_months': Decimal(str(emp.get('tenure_months', 0)))
            }
        })
    
    # Sort attrition by highest risk and take top 10
    attrition_table.sort(key=lambda x: x['risk_score'], reverse=True)
    top_10_risk = attrition_table[:10]
    
    # Write to Analytics Table
    with analytics_table.batch_writer() as batch:
        for dept, hc in headcount_by_dept.items():
            batch.put_item(Item={
                'metric_name': f'headcount_{dept}',
                'date': date_str,
                'value': Decimal(str(hc))
            })
            
        for dept, leave_data in leave_by_dept.items():
            utilization = (leave_data['taken'] / leave_data['quota']) * 100 if leave_data['quota'] > 0 else 0
            batch.put_item(Item={
                'metric_name': f'leave_utilization_{dept}',
                'date': date_str,
                'value': Decimal(str(round(utilization, 2)))
            })
            
        # Store Top 10 Risk
        batch.put_item(Item={
            'metric_name': 'top_10_attrition_risk',
            'date': date_str,
            'value': date_str, # arbitrary value
            'details': top_10_risk
        })
        
        # We can also add dummy recruitment funnel data (hardcoded for the sake of the platform)
        funnel_metrics = {
            'resumes_received': 500,
            'shortlisted': 150,
            'interviewed': 60,
            'offered': 15,
            'joined': 10
        }
        batch.put_item(Item={
            'metric_name': 'recruitment_funnel',
            'date': date_str,
            'value': date_str,
            'details': {k: Decimal(str(v)) for k,v in funnel_metrics.items()}
        })

    return {
        'statusCode': 200,
        'body': json.dumps('Analytics aggregation completed successfully.')
    }

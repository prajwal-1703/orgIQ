import json
import boto3
import os
from collections import defaultdict

dynamodb = boto3.resource('dynamodb')
EMPLOYEES_TABLE = os.environ.get('EMPLOYEES_TABLE', 'OrgIQ-Employees')

def build_org_tree(employees):
    """
    Builds a tree given a list of employee dicts with id and manager_id.
    """
    id_to_node = {}
    for emp in employees:
        id_to_node[emp['employee_id']] = {
            'id': emp['employee_id'],
            'name': emp.get('name', 'Unknown'),
            'title': emp.get('role', 'Employee'),
            'manager_id': emp.get('manager_id'),
            'department': emp.get('department'),
            'children': []
        }

    root = None
    # Attach children to parents
    for emp_id, node in id_to_node.items():
        manager_id = node['manager_id']
        if not manager_id or manager_id == emp_id: # Top level manager / CEO
            if not root:
                root = node
            elif not node.get('manager_id'):
                # Handle possible multiple roots if bad data, wrap in dummy root later if needed.
                pass
        else:
            manager_node = id_to_node.get(manager_id)
            if manager_node:
                manager_node['children'].append(node)

    if not root and len(id_to_node) > 0:
        root = list(id_to_node.values())[0] # Fallback if no specific top manager is found

    return root

def lambda_handler(event, context):
    emp_table = dynamodb.Table(EMPLOYEES_TABLE)
    
    # 1. Fetch all employees
    response = emp_table.scan()
    employees = response.get('Items', [])
    while 'LastEvaluatedKey' in response:
        response = emp_table.scan(ExclusiveStartKey=response['LastEvaluatedKey'])
        employees.extend(response.get('Items', []))

    # 2. Build Tree
    org_tree = build_org_tree(employees)
    
    # 3. Create full response with both tree and flat list
    full_response = {
        'tree': org_tree,
        'employees': employees
    }
    
    return {
        'statusCode': 200,
        'headers': {
            'Access-Control-Allow-Origin': '*',
            'Content-Type': 'application/json'
        },
        'body': json.dumps(full_response, default=str)
    }

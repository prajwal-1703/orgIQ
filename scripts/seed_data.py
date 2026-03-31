import boto3
import random
import uuid

# Configuration
EMPLOYEES_TABLE = 'OrgIQ-Employees'
NUM_EMPLOYEES = 55 # Scaled for exact requirements

DEPARTMENTS = ['Engineering', 'Sales', 'HR', 'Marketing', 'Finance']
FIRST_NAMES = ['Ram', 'Shyam', 'Ramesh', 'Suresh', 'Ganesh', 'Aarav', 'Vihaan', 'Aditya', 'Arjun', 'Sai', 'Ishaan', 'Krishna', 'Aryan', 'Reyansh', 'Ananya', 'Diya', 'Priya', 'Anjali', 'Sneha', 'Kavya']
LAST_NAMES = ['Sharma', 'Verma', 'Gupta', 'Malhotra', 'Iyer', 'Reddy', 'Patel', 'Singh', 'Deshmukh', 'Choudhury', 'Nair', 'Kumar']

dynamodb = boto3.resource('dynamodb', region_name='ap-south-1')

def generate_dummy_data():
    employees = []
    
    # Create CEO
    ceo_id = str(uuid.uuid4())
    ceo = {
        'employee_id': ceo_id,
        'name': f"{random.choice(FIRST_NAMES)} {random.choice(LAST_NAMES)}",
        'department': 'Executive',
        'role': 'CEO',
        'performance_score': 95,
        'leave_days_taken': 10,
        'leave_quota': 30,
        'tenure_months': 120,
        'manager_id': '' # CEO has no manager
    }
    employees.append(ceo)

    # Department Heads
    dept_heads = {}
    for count, dept in enumerate(DEPARTMENTS):
        head_id = str(uuid.uuid4())
        dept_heads[dept] = head_id
        head = {
            'employee_id': head_id,
            'name': f"{random.choice(FIRST_NAMES)} {random.choice(LAST_NAMES)}",
            'department': dept,
            'role': f'VP of {dept}',
            'performance_score': random.randint(80, 100),
            'leave_days_taken': random.randint(5, 20),
            'leave_quota': 30,
            'tenure_months': random.randint(36, 96),
            'manager_id': ceo_id
        }
        employees.append(head)

    # Regular Employees
    for _ in range(NUM_EMPLOYEES - len(employees)):
        dept = random.choice(DEPARTMENTS)
        manager_id = dept_heads[dept]
        
        emp_id = str(uuid.uuid4())
        emp = {
            'employee_id': emp_id,
            'name': f"{random.choice(FIRST_NAMES)} {random.choice(LAST_NAMES)}",
            'department': dept,
            'role': f'{dept} Associate',
            'performance_score': random.randint(40, 100), # varied score for risk
            'leave_days_taken': random.randint(0, 30), # varied leave
            'leave_quota': 30,
            'tenure_months': random.randint(1, 60), # varied tenure
            'manager_id': manager_id
        }
        employees.append(emp)

    return employees

def seed_data():
    table = dynamodb.Table(EMPLOYEES_TABLE)
    
    print(f"Clearing existing data from {EMPLOYEES_TABLE} to prevent duplicates...")
    scan = table.scan()
    with table.batch_writer() as batch:
        for each in scan.get('Items', []):
            batch.delete_item(Key={'employee_id': each['employee_id']})
        while 'LastEvaluatedKey' in scan:
            scan = table.scan(ExclusiveStartKey=scan['LastEvaluatedKey'])
            for each in scan.get('Items', []):
                batch.delete_item(Key={'employee_id': each['employee_id']})
    print("Table cleared.")
    
    data = generate_dummy_data()
    print(f"Seeding {len(data)} employee records...")
    
    with table.batch_writer() as batch:
        for emp in data:
            batch.put_item(Item=emp)
            
    print("Seed complete.")

if __name__ == '__main__':
    seed_data()

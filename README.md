# OrgIQ - Workforce Intelligence Platform

## 📌 The Need for this Project
### The Problem
Organizations often struggle with siloed HR data, decentralized employee records, and an inability to accurately predict workforce attrition. Executives and HR teams lack a unified, real-time dashboard to visualize headcount, track leave utilization, analyze recruitment funnels, and computationally predict which employees are at the highest risk of leaving before it actually happens.

### The Solution (How it Solves the Problem)
**OrgIQ** is a fully automated, serverless HR Analytics Platform. It aggregates employee data in real-time and visualizes it through an elegant, interactive dashboard. By consolidating data from AWS DynamoDB through an API Gateway, it provides:
- Live structural organograms (interactive OrgCharts).
- Predictive Attrition Risk scoring.
- Analytics on departmental leave and recruitment metrics.

---

## 🚀 User Flow
1. **Login & Authentication**: HR Admins visit the secure static web app and authenticate themselves.
2. **Dashboard Overview**: Upon entry, they are greeted by the "Workforce Health Metrics" screen. Here, they analyze big-picture statistics (Headcount, Leave Utilisation, Recruitment progression, and cloud infrastructure health).
3. **Data Drill-down**: Clicking on any chart or metric enables a drill-down modal, revealing exactly which employees make up that specific statistic.
4. **Live Org Chart**: Executives navigate to the "Live Organogram" tab to visually trace the corporate hierarchy, allowing them to instantly see the specific leadership structure and drill down into their specific teams.
5. **Attrition Risk Analysis**: Sorting the Attrition Risk table allows management to proactively isolate high-risk employees (calculated dynamically based on their tenure length, leave fluctuations, and performance scores).

---

## 🛠️ Technologies Used
- **Frontend Layer**: Vanilla JavaScript, HTML5, CSS3 (Glassmorphism UI).
- **Frontend Charting Engine**: Chart.js (Analytics) & Google Charts (OrgChart).
- **Backend Compute**: Python 3.9 (AWS Lambda functions) & AWS EventBridge (CRON jobs).
- **API & Routing**: AWS API Gateway.
- **Database**: AWS DynamoDB (Serverless NoSQL).
- **Hosting & Deployment**: AWS S3 (Static Website Hosting) & PowerShell (CI/CD Automation).

---

## 📁 File Structure & Significance
- **`frontend/index.html`**: The semantic skeleton of the application, containing tabs and the modal structure.
- **`frontend/style.css`**: Defines the refined, modern "Glassmorphic" interface and responsive dashboard interactions.
- **`frontend/app.js`**: The brains of the frontend. It fetches data, powers the dynamic charts, handles pagination, computes risks, and drives drill-down logic.
- **`scripts/seed_data.py`**: A vital local setup utility that ensures the DynamoDB namespace is clean and dynamically generates exactly 55 highly realistic, randomized employee profiles (including the CEO, VPs, and associates) for testing.
- **`lambda/orgchart.py`**: The serverless microservice that connects to DynamoDB, queries the flat records, and serves a properly structured JSON payload through API Gateway.
- **`lambda/aggregator.py`**: A secondary microservice (triggered daily by EventBridge) designed to compile historical metadata and cross-department trends.
- **`setup.ps1`**: The master infrastructure-as-code deployment script. It auto-creates the AWS IAM roles, APIs, buckets, safely injects API endpoints into the JS, and automatically uploads the web package to AWS S3.
- **`cleanup.ps1`**: The teardown safety script. It comprehensively sweeps the AWS account, deleting all resources explicitly created for OrgIQ to prevent ghost-costs.

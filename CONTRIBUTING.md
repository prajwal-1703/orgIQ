# Contributing to OrgIQ 🤝

We love your input! We want to make contributing to this project as easy and transparent as possible, whether it's:
- Reporting a bug
- Discussing the current state of the code
- Submitting a fix
- Proposing new features

## How to Contribute
1. **Fork the Repository**: Create your own copy of the project.
2. **Clone the Repo**: Bring the files to your local machine.
3. **Create a Branch**: Make your feature or bugfix branch (`git checkout -b feature/AmazingFeature`).
4. **Commit your Changes**: Keep commits atomic and descriptive (`git commit -m 'Add some AmazingFeature'`).
5. **Push to the Branch**: Push your changes to your fork (`git push origin feature/AmazingFeature`).
6. **Open a Pull Request**: Submit your Pull Request for review.

---

## 💻 Local Setup & Development
To test your frontend or backend changes locally against a real AWS environment without breaking production:

1. Refer to the deployment steps detailed in `README.md`. 
2. Ensure you have the AWS CLI configured with local Administrator credentials.
3. Run `.\setup.ps1` to spin up a fully isolated, personalized AWS Dev stack (it will generate unique S3 buckets and API Gateways for you).
4. Run `python scripts/seed_data.py` to populate your new mock environment.

When you are done testing, run `.\cleanup.ps1` to seamlessly remove your dev stack and prevent AWS charges.

---

## 🎨 Coding Style & Standards
- **Frontend Architecture**: Stick to modern Vanilla JS (ES6+) where possible. Keep the logic bundled tightly inside `app.js`.
- **UI/UX Aesthetics**: CSS should strictly maintain the existing "Glassmorphism" and Olive design system (`style.css`). External charting libraries (Chart.js, Google Charts) should be loaded strictly via CDN to keep the repository lightweight. Do NOT add massive packages or frameworks (like React) unless universally agreed upon in a GitHub issue first.
- **Backend Python**: Follow `PEP-8` formatting standards. Keep AWS Lambda functions lightweight, rely on `boto3`, and avoid adding unnecessary site-packages natively (use Layers if absolutely forced).

---

## 🐛 Reporting Bugs
Use GitHub Issues to report bugs. Please include:
- A clear, concise description of the bug.
- Step-by-step instructions to reproduce it.
- Which specific component broke (e.g. `OrgChart`, `Seed Script`, `API Gateway`).
- Your OS, browser, and AWS CLI versions.

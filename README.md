# Olist E-Commerce: Customer Retention & Revenue Optimization

![BigQuery](https://img.shields.io/badge/Google_BigQuery-4285F4?style=for-the-badge&logo=google-cloud&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-CC2927?style=for-the-badge&logo=postgresql&logoColor=white)
![Looker Studio](https://img.shields.io/badge/Looker_Studio-4285F4?style=for-the-badge&logo=looker&logoColor=white)

🔗 **[Click Here to View Live Interactive Looker Studio Dashboard](https://datastudio.google.com/reporting/0ace07e4-6b29-43ee-95d2-5f50fd34f33e)**

---

## 📌 Business Objective
Analyze 99,000+ relational e-commerce orders from the Brazilian Olist marketplace to evaluate regional revenue growth, customer repeat-purchase retention, and the operational impact of shipping delays on customer satisfaction.

## 🛠️ Architecture & Tech Stack
```mermaid
flowchart LR
    A[Raw Olist CSVs<br/>4 Relational Tables] --> B[(Google BigQuery<br/>Data Warehouse)]
    B --> C[SQL Views & CTEs<br/>RFM + Delivery SLA]
    C --> D[Looker Studio<br/>Data Blending & Calc Fields]
    D --> E[2-Page Interactive<br/>Executive Dashboard]

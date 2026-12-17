# Canadian Federal Procurement Intelligence

**Where does PSPC contract money go, who depends on it, how competitively is it awarded, and which contracts deserve a second look?**

An end-to-end data analytics project examining Canadian federal procurement contracts awarded by Public Services and Procurement Canada (PSPC). The project uses Python for data cleaning, SQL Server for analytical investigation, and Power BI for interactive reporting.

**Pipeline:** Python (pandas) → SQL Server (T-SQL) → Power BI (DAX + Interactive Dashboards)

---

## Project Overview

| Detail | Description |
|---|---|
| Project | Canadian Federal Procurement Intelligence |
| Domain | Government Procurement Analytics |
| Data Source | CanadaBuys Contract History – Open Government Portal |
| Coverage | June 2023 – November 2026 |
| Organization | Public Services and Procurement Canada (PSPC) |
| Tools | Python (pandas), Microsoft SQL Server, Power BI Desktop |
| Dashboard | 4 analytical pages + 1 supplier drill-through page |

**Author:** [Your Name]  
**LinkedIn:** [Your LinkedIn URL]  
**GitHub:** [Your GitHub URL]

---

## 1. Business Objectives

Government procurement involves substantial public spending across departments, suppliers, categories, and contract types. This project examines how procurement money is distributed, how dependent the system is on major suppliers, how competitively contracts are awarded, and how contract values change after award.

The analysis focuses on five business questions:

| # | Business Question | Dashboard |
|---|---|---|
| 1 | Where does procurement money go across fiscal years, departments, categories, and contract sizes? | Page 1 – Overview |
| 2 | How dependent is procurement spending on a small number of suppliers, and how competitively are contracts awarded? | Page 2 – Suppliers & Competition |
| 3 | How frequently do contracts get amended, when do amendments occur, and how much do contract values change? | Page 3 – Amendments |
| 4 | Which contracts show multiple review signals and should receive further management attention? | Page 4 – Review |
| 5 | What does an individual supplier's contract history and spending look like? | Supplier Profile – Drill-through |

---

## 2. Key Findings

These findings come from the cleaned dataset and SQL analysis. Contract values represent reported cumulative commitments, not actual cash paid.

### Procurement Spending Concentration

- **$66.9 billion** in total reported contract value across 14,842 contracts.
- The 10 mega-contracts valued at $1 billion or more account for approximately **$31.7 billion (47.4%)** of total contract value.
- The median contract value, excluding zero-value contracts, is approximately **$241,482**, substantially lower than the average.
- National Defence accounts for approximately **$21.1 billion** across 3,080 contracts.
- The Canadian Coast Guard accounts for approximately **$18.9 billion**.
- Goods account for 52.6% of contract value, services 42.0%, and construction 5.2%.

### Supplier Dependency

- The largest supplier accounts for approximately **25.2%** of total procurement value.
- Top five suppliers account for 39.1%.
- Top ten suppliers account for 50.3%.
- Approximately 89 suppliers account for 80% of total procurement value.
- Overall supplier concentration (HHI) is approximately 729.
- Goods HHI increased from 2,845 in FY2024-25 to 6,948 in the partial FY2026-27.

### Procurement Competition

- Approximately **25.7%** of contract value with a recorded procurement method was awarded non-competitively.
- Non-competitive procurement represents 33.8% of services value and 20.9% of goods value.
- National Defence and the Canadian Space Agency show relatively high non-competitive value shares.
- 1,202 contracts, representing approximately 15.6% of total value, have no recorded procurement method.

### Contract Amendments

- Approximately 32.7% of the 14,041 standard-format contracts have at least one amendment.
- Among usable amended contracts, the median value increase is approximately 8.2%.
- 732 amended contracts grew by 20% or more.
- 384 amended contracts more than doubled in value.

### Contract Review Prioritization

An exploratory review model combines four signals:

1. Contract value in the top 5%.
2. Three or more amendments.
3. Contract value growth of at least 20%.
4. Non-competitive procurement method.

The Power BI dashboard allows users to adjust review thresholds and identify contracts that meet multiple signals.

These are prioritization indicators only. They do not establish fraud, misconduct, or procurement irregularities.

---

## 3. Power BI Dashboard

The Power BI report provides an interactive procurement overview with four analytical pages and one supplier drill-through page.

### Page 1 – Overview

Provides a high-level summary of procurement spending and contract distribution.

Key analysis:
- Total contract value, number of contracts, and supplier KPIs.
- Spending trends across fiscal years.
- Procurement value by department.
- Procurement category distribution.
- Mega-contract versus regular-contract analysis.
- Dynamic metric selection and interactive slicers.

### Page 2 – Suppliers & Competition

Examines supplier dependency, spending concentration, and procurement competition.

Key analysis:
- Top-N supplier ranking with an adjustable parameter.
- Top suppliers versus remaining suppliers.
- Supplier market share and concentration.
- HHI analysis by fiscal year and procurement category.
- Competitive versus non-competitive procurement.
- Non-competitive value distribution across departments.

### Page 3 – Amendments

Examines contract changes after the initial award.

Key analysis:
- Contract amendment rate.
- Number and distribution of amendments.
- Original versus latest contract values.
- Absolute and percentage value changes.
- Time between contract award and first amendment.
- Department and procurement category heatmap.
- Adjustable contract growth thresholds.

### Page 4 – Review

Provides an interactive contract prioritization framework.

Key analysis:
- Contracts matching multiple review signals.
- Adjustable minimum contract value.
- Adjustable minimum amendment count.
- Adjustable minimum percentage growth.
- Adjustable minimum number of review signals.
- Contract-level review list and associated value.
- Signal breakdown for identifying contracts requiring further examination.

### Supplier Profile – Drill-through

A dedicated supplier-level analytical page.

Users can right-click a supplier in a supported visual and navigate to the Supplier Profile page to examine:
- Individual supplier contract history.
- Contract values and counts.
- Procurement categories.
- Fiscal-year spending trends.
- Amendment activity.

### Power BI Techniques Implemented

- Fiscal-year date table (April–March).
- DAX measures using variables and conditional logic.
- What-if parameters for interactive analysis.
- Field parameters for dynamic metric selection.
- Dynamic headlines.
- Conditional formatting.
- Heatmap matrices.
- Drill-through navigation.
- Edit interactions between visuals.
- Interactive slicers and filters.
- Custom Power BI theme.
- Full HD dashboard layout (1920 × 1082).

---

## 4. Data Source and Cleaning

**Source:** CanadaBuys Contract History, available through the Government of Canada's Open Government Portal.

The dataset covers contracts awarded by Public Services and Procurement Canada (PSPC), rather than all federal procurement.

### Dataset Overview

| Attribute | Value |
|---|---:|
| Original rows | 24,632 |
| Original columns | 91 |
| Contract-level rows after cleaning | 14,842 |
| Record-level rows | 24,632 |

### Data Grain Decision

One of the most important data preparation decisions involved identifying the correct data grain.

The `totalContractValue` field repeats across amendment records belonging to the same contract. Summing this field directly across all records produces an inflated total of approximately **$154.9 billion**.

The correct contract-level total is approximately **$66.9 billion**.

To prevent double-counting, the project uses two separate analytical tables:

| Table | Rows | Purpose |
|---|---:|---|
| `contracts` | 14,842 | Contract-level totals, counts, spending, and supplier analysis |
| `records` | 24,632 | Original awards, amendment history, record amounts, and dates |

This approach ensures that portfolio-level metrics and amendment-level metrics use the appropriate level of detail.

### Data Cleaning Methodology

Data cleaning was performed using Python and pandas in:

`notebooks/01_data_cleaning.ipynb`

Key cleaning activities:

- Trimmed trailing spaces that caused contract references to split into separate identifiers.
- Removed fully empty columns and duplicate French-language columns.
- Converted Excel serial dates into proper date formats.
- Removed invalid placeholder end dates from 2099 or later.
- Standardized country and province names.
- Standardized department names and consolidated spelling variations.
- Normalized supplier names by handling accents, punctuation, and common company suffixes.
- Identified and flagged older reporting-format records.
- Retained negative record amounts because they can represent amendments that reduce contract value.

### Data Quality Findings

| Issue | Finding |
|---|---:|
| Contracts without award dates | 279 ($4.27B) |
| Zero-value contracts | 4,073 |
| Contracts without recorded procurement method | 1,202 |
| Records with blank amounts | 3,792 |
| Older-format contracts | 801 |

These data gaps are handled according to the requirements of each analytical calculation rather than being indiscriminately removed.

---

## 5. SQL Server Analysis

**Database:** `ProcurementDB`  
**Language:** T-SQL

SQL Server is used for data validation, analytical views, contract-level aggregation, supplier concentration, competition analysis, amendment investigation, and review prioritization.

### Analytical Views

Three main SQL views support the analysis and Power BI reporting:

| View | Purpose |
|---|---|
| `dbo.v_contracts` | Contract-level fiscal-year analysis |
| `dbo.v_contracts_pbi` | Power BI-ready attributes, including department groups, procurement categories, method groups, size bands, and amendment bands |
| `dbo.v_value_change` | Reliable original-to-latest contract value comparisons |

### SQL Techniques Used

- Common Table Expressions (CTEs).
- Window functions: `LAG()`, `DENSE_RANK()`, `ROW_NUMBER()`.
- Running totals and cumulative percentages.
- `PERCENTILE_CONT()` for median calculations.
- Conditional aggregation.
- Fiscal-year calculations.
- Supplier concentration calculations.
- Original-to-latest contract value comparisons.
- Data quality validation.
- Analytical views for Power BI integration.

### Key SQL Analysis Results

| Metric | Result |
|---|---:|
| Total contract value | $66,908,592,319 |
| Number of contracts | 14,842 |
| Distinct suppliers | 6,850 |
| Median contract value (excluding $0) | ~$241,482 |
| Mega-contracts ($1B+) | 10 (47.4% of value) |
| Top 1 supplier share | 25.2% |
| Top 5 supplier share | 39.1% |
| Top 10 supplier share | 50.3% |
| Suppliers accounting for 80% of value | 89 |
| Overall supplier HHI | ~729 |
| Non-competitive share (known methods) | 25.7% |
| Contracts without recorded procurement method | 1,202 |
| Amendment rate (standard format) | 32.7% |
| Usable original-to-latest comparisons | 7,663 |
| Median percentage change (amended contracts) | ~8.2% |
| Amended contracts growing by at least 20% | 732 |

SQL establishes the foundational analytical results. Power BI builds on these results through interactive calculations, dynamic rankings, adjustable parameters, filtering, and additional visual analysis.

---

## 6. Project Workflow

The project follows an end-to-end analytics workflow:

1. **Data Collection:** Obtained CanadaBuys contract history data from the Government of Canada's Open Government Portal.
2. **Data Cleaning:** Used Python and pandas to clean, standardize, validate, and separate contract-level and record-level data.
3. **Database Development:** Loaded the cleaned datasets into Microsoft SQL Server.
4. **SQL Analysis:** Developed analytical views and queries covering procurement spending, supplier dependency, competition, amendments, and review prioritization.
5. **Data Visualization:** Built an interactive Power BI dashboard using DAX, slicers, parameters, and advanced visual interactions.
6. **Documentation:** Documented business findings, data assumptions, analytical methodology, and project limitations.

---

## 7. Limitations and Assumptions

- **Contract value is not cash paid:** Reported contract value represents cumulative committed contract amounts, not actual payments made.
- **Limited organizational scope:** The dataset covers contracts awarded by PSPC, not all federal government procurement.
- **Partial fiscal years:** FY2023-24 and FY2026-27 are partial reporting periods and should not be compared directly with complete fiscal years without considering coverage.
- **Source format changes:** The source dataset was restructured in March and April 2026, creating differences between older and newer records.
- **Amendment reporting:** Amendment metrics generally exclude older-format contracts because their amendment information is incomplete.
- **Limited value-change coverage:** Original-to-latest comparisons are restricted to 7,663 contracts with reliable original and latest amounts.
- **Extreme percentage changes:** Some percentage increases are unusually high because the original contract value was very small. Absolute changes should also be considered.
- **Supplier standardization:** Supplier cleaning consolidates obvious spelling and formatting variations but does not identify all parent/subsidiary relationships or historical company name changes.
- **Review model assumptions:** Review signals are exploratory prioritization indicators, not evidence of fraud, misconduct, or wrongdoing.
- **Static dashboard insights:** Written insight text describes the default reporting view and does not dynamically change with every filter selection.

---

## 8. Repository Structure

```text
canadian-federal-procurement-intelligence/
│
├── data/
│   ├── raw/
│   │   └── Original source dataset
│   │
│   └── processed/
│       ├── contracts_level_clean.csv
│       └── contracts_records_clean.csv
│
├── notebooks/
│   └── 01_data_cleaning.ipynb
│
├── sql/
│   └── procurement_analysis.sql
│
├── screenshots/
│   ├── 01_overview.png
│   ├── 02_suppliers_competition.png
│   ├── 03_amendments.png
│   ├── 04_review.png
│   └── 05_supplier_profile.png
│
├── README.md
└── .gitignore
```

**Note:** The original source dataset is not redistributed in this repository. Users should obtain it from the official Open Government Portal and review the applicable Open Government Licence – Canada before use.

---

## 9. How to Run the Project

### Prerequisites

- Python 3.x
- pandas
- Jupyter Notebook
- Microsoft SQL Server
- SQL Server Management Studio (SSMS)
- Power BI Desktop

### Step 1 – Data Cleaning

1. Download the CanadaBuys contract history dataset from the Open Government Portal.
2. Place the original dataset inside `data/raw/`.
3. Open `notebooks/01_data_cleaning.ipynb`.
4. Execute the notebook to generate the cleaned contract-level and record-level CSV files.
5. Confirm that the processed files are saved inside `data/processed/`.

### Step 2 – SQL Server Setup

1. Create a SQL Server database named `ProcurementDB`.
2. Open SQL Server Management Studio.
3. Execute the SQL scripts in the following order:

   - `load_contracts.sql`
   - `load_records.sql`
   - `procurement_analysis.sql`

4. Verify the loaded record counts and analytical results.

### Step 3 – Power BI Dashboard

1. Open `powerbi/Canadian_Procurement.pbix` using Power BI Desktop.
2. Configure the SQL Server connection if prompted.
3. Refresh the dataset.
4. Import the custom theme through **View → Themes → Browse for themes**.
5. Explore the four analytical pages and Supplier Profile drill-through functionality.

---

## 10. Conclusion

Canadian Federal Procurement Intelligence transforms publicly available government contract data into an interactive analytical reporting solution.

By combining Python-based data preparation, SQL Server analytical queries, and Power BI visualization, the project goes beyond basic spending summaries to investigate:

- Where public procurement money is distributed.
- How concentrated procurement spending is among major suppliers.
- How competitive procurement awards are.
- How contract values and terms change after award.
- Which contracts exhibit multiple signals that may warrant additional management review.

The project demonstrates an end-to-end data analytics workflow, from raw data validation and cleaning to business analysis, interactive reporting, and decision-support insights.

---

## About the Author

Graduate student in the Master of Applied Computing program at the University of Windsor, building practical experience in data analytics, SQL, Python, and Power BI.

Interested in applying analytical and technical skills to real-world business problems, transforming complex datasets into meaningful insights, and supporting data-driven decision-making.


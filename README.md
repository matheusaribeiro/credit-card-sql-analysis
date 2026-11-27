# Credit Card Launch Analysis — SQL & Power BI Project

**Who should a bank's new credit card be built for? A PostgreSQL analysis of 4,000 customers and 864,000 spend records, delivered as a Power BI report.**

![Power BI overview](images/pbi-01-overview.png)

**Tools:** PostgreSQL 16 · SQL · Power BI (PBIP: TMDL model + PBIR report) · DAX
**Skills:** Data quality checks · Aggregations and joins · CTEs and views · Window functions (`RANK`, `NTILE`, `SUM() OVER`) · `FILTER` clauses · DAX measures validated against SQL · Report design · Customer segmentation · Business recommendations

*Portfolio project built on simulated bank customer data. Amounts are in Indian rupees (INR).*

---

## The business question

Mitron Bank, a legacy bank based in Hyderabad, India, wants to launch a new line of credit cards. Before committing, its strategy team asked for a pilot analysis of a sample of customers: **who would use a credit card the most, where do they spend, and which card features would drive usage?**

| 4,000 | 864,000 | 5 | 6 |
|:-:|:-:|:-:|:-:|
| customers | spend records | cities | months (May – Oct) |

The key metric is **income utilization %**: average monthly spend ÷ average monthly income. The higher it is, the more likely a customer is to use a credit card.

## Key insights

| # | Finding | What it means for the card |
|---|---|---|
| 1 | **Salaried IT employees aged 25–45 are the core segment:** 22% of customers but **34% of all spend**, with 53.5% income utilization (vs 40.0% for everyone else). | Design the flagship card around this group |
| 2 | **City matters more than income.** Mumbai (51.6%) and Delhi NCR (48.1%) use far more of their income than Chennai (31.1%), even though average incomes are almost identical across the five cities. | Launch in Mumbai, Delhi NCR and Bengaluru first |
| 3 | **Bills, groceries and electronics are half of all spend** (19.8%, 16.3% and 15.0%). | Rewards on everyday spend, not only on luxury categories |
| 4 | **Credit cards already carry 40.7% of spend**, ahead of UPI (26.5%). But customers aged 21–24 pay more with UPI (35.5%) than with cards (33.8%), and freelancers have the lowest card share (34.4%). | A UPI-linked card for young customers; a flexible limit for freelancers |
| 5 | **Spending needs differ by group.** Ages 21–24 spend most on entertainment, electronics and apparel; 35+ on health & wellness; women have health & wellness and travel in their top 3. | Targeted benefit bundles instead of one generic card |
| 6 | **Spend rises 70% from May to a September peak** (₹68M → ₹116M), then drops in October. | Time the launch and first promotions before the August–September peak |

| | |
|:-:|:-:|
| ![Spend by category](images/02-spend-by-category.png) | ![Payment mix](images/03-payment-mix.png) |

![Monthly trend](images/04-monthly-trend.png)

## Credit card feature recommendations

1. **Everyday rewards card for the core segment** (IT salaried, 25–45, top 3 metros): cashback on bills, groceries and electronics, plus no-cost EMI on electronics purchases.
2. **Entry card for young customers (21–24)**: linked to UPI so it fits how they already pay, with entertainment, electronics and apparel offers.
3. **Health & travel benefits**: health & wellness and travel rewards for customers aged 35+ and for women, where those categories rank in the top 3.
4. **Flexible limits for freelancers**: they use 45.7% of their income but put the smallest share of it on cards (34.4%). Irregular income makes a flexible limit the main selling point.
5. **Festive-season campaign**: launch before August, with bonus rewards during the August–September peak.

*These are hypotheses from a 4,000-customer sample, to be validated by the product team.*

---

## How it was built

```
2 CSV files → PostgreSQL tables → Data quality checks → Demographics → Key metric → Spending → Segments
```

All the analysis is in one script, [`credit_card_analysis.sql`](credit_card_analysis.sql), which runs from start to finish:

| Section | What it does |
|---|---|
| 0 · Setup | Creates the two tables with a primary key and a foreign key, and loads the CSVs |
| 1 · Data quality | Row counts, grain check (216 rows per customer = 6 months × 9 categories × 4 payment types), duplicates, value ranges, outliers |
| 2 · Demographics | Customer mix by gender, age, marital status, city, occupation and income range, saved as a `customer_profile` view |
| 3 · Key metric | Builds the `customer_utilization` view and breaks income utilization down by every attribute |
| 4 · Spending | Spend by category, payment type and month; top 3 categories per group with `RANK()`; credit card share with `FILTER` |
| 5 · Segments | Age × occupation segments, the core-segment sizing, income classes with `NTILE()`, and income position per city with `FIRST_VALUE`, `NTH_VALUE` and `LAST_VALUE` |

### The bug that changed the key metric
My first version of income utilization used `AVG(spend)` per customer. That gave numbers far too low. The reason is the grain: each row in `fact_spends` is one customer × month × category × payment type, so `AVG(spend)` averages **216 small slices** of spending, not the monthly total. The fix is `SUM(spend) / 6 months / monthly income`, which gives an average utilization of **42.95%**.

### Data quality: issues found
- **48 customers spent more than their monthly income in a single month**, all in September. This can be legitimate (festive-season purchases on credit), but it should be confirmed with the bank before the figures are used for credit limits.
- **The data dictionary doesn't match the files:** it lists `average_income`, `spends` and "Delhi-NCR", while the CSVs use `avg_income`, `spend`, "Delhi NCR" and a `marital status` column with a space. The setup script maps these to clean column names.
- No duplicates, no missing rows and no zero or negative spends: every customer has exactly 216 spend records.

---

## Power BI report

The same analysis as a 4-page interactive report, filterable by city, age group, occupation and gender. Open [`Credit Card Analysis.pbip`](Credit%20Card%20Analysis.pbip) in Power BI Desktop.

- **Model:** star schema with `fact_spends` (864,000 rows) and `dim_customers`, loaded from the two CSVs through a `DataFolder` parameter
- **13 DAX measures** in display folders, each with a description. `Income Utilization %` averages each customer's monthly spend ÷ income, exactly like the SQL view; the report figures were checked against the SQL results (42.95% overall)
- **Pages:** Overview · Spending · Segments · Recommendations, with chart titles that state the finding

| | |
|:-:|:-:|
| ![Spending](images/pbi-02-spending.png) | ![Segments](images/pbi-03-segments.png) |

![Recommendations](images/pbi-04-recommendations.png)

---

## Built with AI

| I built the foundation | AI accelerated | I decided and validated |
|---|---|---|
| Loaded the data into PostgreSQL | Diagnosed and fixed the income-utilization metric | Scope and report pages |
| Demographic classification queries | Data quality checks | Which segments matter and why |
| Spending queries by category, payment, month, gender, city and occupation | Organized the work into one documented script | Reviewed every query result |
| Window-function exploration (`FIRST_VALUE`, `NTH_VALUE`, `NTILE`) | Segment sizing and charts | Final recommendations |
| First Power BI version of the dashboard | Rebuilt the Power BI model, measures and pages as code | A completely new layout; checked every number against SQL |

**Tools:** Claude, working against a PostgreSQL database and the Power BI Modeling MCP server.

---

## How to run it

**SQL**

1. Install PostgreSQL and create an empty database (for example `mitron`).
2. Open a terminal in this folder and run:
   ```
   psql -d mitron -f credit_card_analysis.sql
   ```
   The setup section uses `\copy`, a psql command. In DBeaver or pgAdmin, run the `CREATE TABLE` statements, import the two CSVs with the import wizard, and then run the rest of the script.

**Power BI**
1. Open `Credit Card Analysis.pbip` in Power BI Desktop.
2. Go to **Transform data → Edit parameters** and set `DataFolder` to the folder where you saved this repository, ending with a backslash.
3. Click **Refresh**.

## Repository structure
```
├── credit_card_analysis.sql           # The full analysis, sections 0–5
├── Credit Card Analysis.pbip          # Power BI report: open this in Power BI Desktop
├── Credit Card Analysis.Report/       # Report pages (PBIR)
├── Credit Card Analysis.SemanticModel/ # Model and DAX measures (TMDL)
├── dim_customers.csv                  # 4,000 customers: age, city, occupation, gender, income
├── fact_spends.csv                    # 864,000 rows: customer × month × category × payment type
└── images/                            # Charts and report screenshots used in this README
```

---

**Matheus Ribeiro** · PMP · MBA, Duke University
[LinkedIn](LINKEDIN_URL) · [GitHub](https://github.com/matheusaribeiro)

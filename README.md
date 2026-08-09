# E-Commerce-Data-Platform-Using-Microsoft-Fabric

> An end-to-end data engineering & analytics project built on **Microsoft Fabric**
<img src="Images/Project Architecture.png"/>

## Project Overview
An end-to-end data engineering & analytics project built on **Microsoft Fabric**, implementing a full **Medallion Architecture** (Bronze → Silver → Gold) on top of the [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle), culminating in a Power BI Direct Lake report. This project simulates a real-world e-commerce analytics platform, ingesting data from multiple heterogeneous sources (on-prem SQL Server and AWS S3), processing it through a layered Lakehouse/Warehouse architecture, and delivering business-ready insights through an interactive dashboard.

## Repository Structure

```
E-Commerce-Data-Platform-Using-Microsoft-Fabric/
├── Dataset/
│   ├── olist_customers_dataset.csv
│   ├── olist_geolocation_dataset.csv
│   ├── olist_order_items_dataset.csv
│   ├── olist_order_payments_dataset.csv
│   ├── olist_order_reviews_dataset.csv
│   ├── olist_orders_dataset.csv
│   ├── olist_products_dataset.csv
│   ├── olist_sellers_dataset.csv
│   ├── product_category_name_translation.csv
├── Images/
│   ├── Dashboard.png
│   ├── Project Architecture.png
├── Scripts/
│   ├── sp_build_gold_ecommerce.sql
└── README.md
```

**Data sources:**
- On-prem SQL Server (via On-premises Data Gateway): `customers`, `orders`, `order_items`, `order_payments`, `sellers`, `products` - these tables created from csv files in Dataset folder through SSMS import wizard
- AWS S3: `geolocation.csv`, `order_reviews.csv`

### Bronze Layer — `lh_bronze_ecommerce` (Lakehouse)

Raw ingestion layer, one-to-one with source systems, no transformations applied.

| Source | Ingestion Method | Tables |
|---|---|---|
| AWS S3 | Shortcut | `geolocation`, `order_reviews` |
| SQL Server | Mirroring | `customers`, `orders`, `order_payments` |
| SQL Server | Copy Job (Pipeline) | `order_items`, `sellers`, `products` |

### Silver Layer — `wh_silver_ecommerce` (Warehouse)

Cleaned, conformed, and standardized data built with **Dataflow Gen2**, reading from Bronze and writing to a Warehouse destination.

Key transformations:
- Deduplication on primary keys
- Type casting and standardization (dates, decimals, text trimming)
- English category name enrichment via `product_category_name_translation`
- Geolocation aggregation (many rows per zip → one row per `zip_code_prefix`)
- Null handling and data quality flags (e.g. invalid delivery dates)

### Gold Layer — `wh_gold_ecommerce` (Warehouse — Star Schema)

Business-ready dimensional model, built entirely with a single **T-SQL stored procedure** (`sp_build_gold_ecommerce`) using cross-warehouse queries against Silver.

**Dimensions:** `dim_date`, `dim_customer`, `dim_seller`, `dim_product`, `dim_geolocation`
**Facts:** `fact_order_items`, `fact_order_payments`, `fact_reviews`

**Relationships:**
- `dim_date` → `fact_order_items`, `fact_order_payments`, `fact_reviews` (via `date_key`)
- `dim_customer`, `dim_product`, `dim_seller` → `fact_order_items` (via surrogate keys)
- `dim_geolocation` → `dim_customer`, `dim_seller` (snowflaked via `zip_code_prefix`)

### Semantic Model & Reporting

- **Power BI semantic model** built in **Direct Lake mode** directly on `wh_gold_ecommerce`, with no data duplication or scheduled refresh needed.
<img src="Images/Dashboard.png"/>

## Tech Stack

| Category | Tools |
|---|---|
| Platform | Microsoft Fabric |
| Ingestion | On-premises Data Gateway, Mirroring, Copy Activity, OneLake Shortcuts |
| Transformation | Dataflow Gen2 (Power Query), T-SQL (Stored Procedures) |
| Storage | Fabric Lakehouse (Delta), Fabric Warehouse |
| Orchestration | Fabric Data Pipelines |
| Semantic Layer | Power BI Direct Lake |
| Visualization | Power BI Desktop / Service |
| Source Systems | SQL Server, AWS S3 |

```

## Key Design Decisions

- **Medallion Architecture** to separate raw, cleansed, and business-ready data, improving governance and traceability.
- **Warehouse for Silver & Gold** instead of Lakehouse, favoring T-SQL for transformation logic and stronger ACID guarantees over multi-table operations.
- **Direct Lake** semantic model to avoid import/refresh overhead while keeping near-real-time query performance directly against OneLake storage.
- **Single consolidated stored procedure** for Gold layer builds, simplifying pipeline orchestration to a single activity.

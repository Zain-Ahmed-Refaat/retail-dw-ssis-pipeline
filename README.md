# Retail Data Warehouse — SSIS ETL Pipeline

An end-to-end ETL pipeline built with **SQL Server Integration Services (SSIS)** that
extracts data from a simulated retail OLTP system, transforms it, and loads it into a
**Kimball-style Star Schema** data warehouse — including **SCD Type 1** and
**SCD Type 2** dimension handling and an **incremental (delta) fact load**.

## Architecture

```
RetailSource (OLTP)  →  SSIS Packages  →  RetailDW (Star Schema)
    Products                                DimProduct   (SCD1)
    Stores                                  DimStore     (SCD1)
    Employees                               DimEmployee  (SCD1)
    Customers                               DimCustomer  (SCD2)
    Sales                                   DimDate
                                             FactSales    (incremental load)
```

Six SSIS packages, orchestrated by a master package:

| Package | Pattern | Notes |
|---|---|---|
| `DimDate.dtsx` | Static reference | Pre-populated by SQL script (skipped in SSIS, Run it in SSMS) |
| `DimProduct.dtsx` | Staging + T-SQL `MERGE` (SCD1) | Insert new / update changed |
| `DimStore.dtsx` | Staging + T-SQL `MERGE` (SCD1) | Same pattern |
| `DimEmployee.dtsx` | Staging + T-SQL `MERGE` (SCD1) | Resolves `StoreKey` via JOIN in the MERGE |
| `DimCustomer.dtsx` | Staging + 2-step `UPDATE`/`INSERT` (**SCD2**) | Full history tracking — old versions are expired, not overwritten |
| `FactSales.dtsx` | SSIS Lookups + **incremental load** (`WHERE SaleID > @MaxSaleID`) | Only new sales are extracted on each run |
| `master.dtsx` | Orchestrator | Runs all packages in dependency order via Execute Package Tasks |

> **Why staging + MERGE instead of the classic Lookup/OLE DB Command pattern for the
> dimensions?** The Arabic-language source data triggered SSIS code page conflicts
> (1256 vs 1252) inside row-by-row transformations. Landing the raw extract in a
> staging table and letting SQL Server's native `MERGE` do the set-based upsert avoids
> that entirely, and is also the higher-performance, more common pattern in production
> SSIS pipelines.

## Prerequisites

- **SQL Server** (any recent edition) with Windows Authentication
- **Visual Studio** with the **SQL Server Integration Services (SSDT)** extension installed
- SSMS (or Azure Data Studio) to run the setup SQL scripts

## Setup — from clone to first run

### 1. Clone the repo
```bash
git clone https://github.com/Zain-Ahmed-Refaat/retail-dw-ssis-pipeline.git
cd retail-dw-ssis-pipeline
```

### 2. Create the databases
Run the scripts in **this exact order** in SSMS:

```
sql/01_create_source_db.sql        -- creates RetailSource + sample OLTP data
sql/02_create_dw_schema.sql        -- creates RetailDW star schema + DimDate + "Unknown" members
sql/03_create_staging_tables.sql   -- creates staging tables used by the SSIS packages
```

(`sql/04_merge_dimensions.sql` and `sql/05_test_pipeline.sql` are reference/test
scripts — don't run them yet, see steps below.)

### 3. Open the SSIS project in Visual Studio
- **File → Open → Project/Solution** → select the `.sln` file
- In **Solution Explorer**, confirm the two Connection Managers point to your local
  SQL Server instance:
  - `RetailSource_OLEDB`
  - `RetailDW_OLEDB`
  
  If your instance name is different, double-click each connection manager and update
  the server name (they're set up for Windows Authentication, so no password is stored).

### 4. Run the pipeline
Open `master.dtsx` and press **F5** (or the green Start button) inside Visual Studio.

This runs all six packages in the correct order:
```
DimStore + DimProduct  →  DimEmployee  →  DimCustomer  →  FactSales
```

### 5. Verify the load
In SSMS, against `RetailDW`:
```sql
SELECT COUNT(*) FROM FactSales;
SELECT * FROM DimCustomer WHERE IsCurrent = 1;
```

## Testing the pipeline (optional but recommended)

`sql/05_test_pipeline.sql` simulates real-world changes on the source system — a new
product, a price update, a new store/employee, a new customer, and **a customer
changing city** (to exercise the SCD Type 2 logic) — followed by verification queries.

1. Run the first half of the script (the `INSERT`/`UPDATE` statements) against `RetailSource`
2. Re-run `master.dtsx` in Visual Studio
3. Run the second half (the `SELECT` verification queries) against `RetailDW`

For the SCD2 check specifically, you should see **two rows** for the customer that
changed city: one with `IsCurrent = 0` and an `EndDate` set (the old version), and one
with `IsCurrent = 1` and `EndDate = NULL` (the current version).

## Analytical queries

See `sql/analytical_queries.sql` *(if present)* for sample business questions this
warehouse can answer — e.g. average price per district, best-selling product
categories, top-performing agents.

## Design notes

- Every dimension table has a seeded **"Unknown" member (key = -1)** so that a
  `FactSales` row is never blocked by a failed lookup — it degrades gracefully instead
  of failing the load.
- `FactSales` uses `SaleID` as a natural/business key with a `UNIQUE` constraint, and
  the extract query filters on `SaleID > @MaxSaleID` (a package variable populated by
  an `Execute SQL Task` at the start of the package) — this makes the fact load
  **idempotent and incremental**, avoiding duplicate-key errors on re-runs.
- `DimCustomer` tracks `StartDate`, `EndDate`, and `IsCurrent` — the standard Kimball
  SCD Type 2 pattern — instead of the (now largely deprecated) SSIS SCD Wizard
  component.

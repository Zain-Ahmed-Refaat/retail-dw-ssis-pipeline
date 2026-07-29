# Retail Data Warehouse — SSIS Build Guide

Mirrors the Informatica IICS project (same Star Schema, same patterns) but implemented
in SSIS using Visual Studio + SSDT. Six packages, same logic as the six Informatica mappings.

## 0. Setup

1. Run `sql/01_create_source_db.sql` → creates **RetailSource** with sample OLTP data
2. Run `sql/02_create_dw_schema.sql` → creates **RetailDW** star schema + DimDate + "Unknown" members
3. Open Visual Studio → **New Project** → **Integration Services Project** → name it `RetailDW_SSIS`
4. In Solution Explorer → **Connection Managers** → right-click → **New OLE DB Connection**
   - Create TWO connection managers: `RetailSource_OLEDB` and `RetailDW_OLEDB`
   - Use "Native OLE DB\SQL Server Native Client 11.0" (or MSOLEDBSQL), Windows Authentication

---

## Package 1: DimDate.dtsx

Simplest package — DimDate is already populated by the SQL script directly, so this
package just needs to exist for completeness/orchestration. Add a single **Execute SQL Task**
that runs a `SELECT COUNT(*) FROM DimDate` as a sanity check (fails the package if empty).

*(Best practice: keep DimDate populated by SQL script or a Script Task with a date range loop,
since it's static reference data, not something extracted from a changing source.)*

---

## Package 2: DimProduct.dtsx — SCD Type 1 pattern
**Equivalent to Informatica: Lookup + Router + Insert/Update**

**Data Flow Task** containing:

1. **OLE DB Source** (`RetailSource_OLEDB`)
   ```sql
   SELECT ProductID, ProductName, Category, UnitPrice FROM Products
   ```

2. **Lookup Transformation** (`RetailDW_OLEDB`)
   - Reference table: `DimProduct`
   - Match on: `ProductID`
   - Redirect rows to **"no match output"** for new rows (this replaces Informatica's Router)
   - On the "match found" output, pull back `ProductKey` for use in updating

3. **Conditional Split** on the matched rows (optional — only needed if you want to skip
   unchanged rows to avoid unnecessary updates): compare source `UnitPrice`/`Category` against
   looked-up values; route only rows where something changed to the update path.

4. Two destinations:
   - **No Match output → OLE DB Destination** → `DimProduct` (INSERT, new rows)
   - **Match/Changed output → OLE DB Command** → `UPDATE DimProduct SET ProductName=?, Category=?, UnitPrice=?, ETL_UpdateDate=SYSDATETIME() WHERE ProductID=?`

**Data Flow diagram:**
```
OLE DB Source (Products)
     |
Lookup (DimProduct on ProductID)
   /            \
No Match      Match Found
   |               |
OLE DB          OLE DB Command
Destination     (UPDATE DimProduct)
(INSERT)
```

---

## Package 3: DimStore.dtsx
Identical pattern to DimProduct, applied to `Stores` → `DimStore` (match on `StoreID`).

---

## Package 4: DimEmployee.dtsx
Same pattern, applied to `Employees` → `DimEmployee` (match on `EmployeeID`).
**Extra step:** add a second **Lookup** on `DimStore` (match `StoreID`) to resolve
`StoreKey` before inserting/updating — since DimEmployee has a FK to DimStore.
Run this package **after** DimStore completes (see Control Flow section).

---

## Package 5: DimCustomer.dtsx — SCD Type 2 pattern
**Equivalent to Informatica: SCD Type 2 Fan-out**

This is the most important package to get right — best practice is the manual
"Kimball Method" approach (more transparent and debuggable than the built-in SCD Wizard,
which is deprecated in newer SSDT versions in favor of third-party/Kimball components).

1. **OLE DB Source**: `SELECT CustomerID, CustomerName, Email, City, Phone FROM Customers`

2. **Lookup Transformation** on `DimCustomer` (match `CustomerID` **AND** `IsCurrent = 1`)
   - Redirect "no match" rows → these are brand-new customers → INSERT path
   - "Match found" rows → pull back `CustomerKey`, `CustomerName`, `Email`, `City`, `Phone`
     (the *current* DW values) alongside the incoming source values

3. **Conditional Split** on matched rows — compare source columns vs. looked-up DW columns:
   ```
   Email != DW_Email || City != DW_City || Phone != DW_Phone
   ```
   - **Changed** rows → go through the SCD2 expiration + new-version path
   - **Unchanged** rows → discard (no action needed)

4. For **Changed** rows, split into two destinations:
   - **OLE DB Command**: `UPDATE DimCustomer SET EndDate = SYSDATETIME(), IsCurrent = 0 WHERE CustomerKey = ?` (expire old version)
   - **OLE DB Destination** → INSERT new row into `DimCustomer` with `StartDate = SYSDATETIME()`, `EndDate = NULL`, `IsCurrent = 1`

5. For **No Match** (new customer) rows → **OLE DB Destination** → INSERT with `IsCurrent = 1`

**Data Flow diagram:**
```
OLE DB Source (Customers)
     |
Lookup (DimCustomer WHERE IsCurrent=1, match CustomerID)
   /                        \
No Match                 Match Found
   |                          |
INSERT new              Conditional Split (changed?)
(IsCurrent=1)              /            \
                       Changed        Unchanged
                       /      \           |
              OLE DB Command  INSERT    (discard)
              (expire old)   new version
                             (IsCurrent=1)
```

---

## Package 6: FactSales.dtsx
**Equivalent to Informatica: Joiner with Master Outer Join + multiple Lookups**

1. **OLE DB Source**: `SELECT SaleID, ProductID, StoreID, EmployeeID, CustomerID, SaleDate, Quantity, UnitPrice, TotalAmount FROM Sales`

2. Chain **4 Lookup Transformations** (one per dimension), each configured with:
   **"Redirect rows to no match output"** instead of failing the package — this is the
   SSIS equivalent of a Master Outer Join, so a missing dimension member doesn't kill the load.
   - Lookup on `DimProduct` (match `ProductID`) → returns `ProductKey`
   - Lookup on `DimStore` (match `StoreID`) → returns `StoreKey`
   - Lookup on `DimEmployee` (match `EmployeeID`) → returns `EmployeeKey`
   - Lookup on `DimCustomer` WHERE `IsCurrent=1` (match `CustomerID`) → returns `CustomerKey`

3. **Derived Column** to compute `DateKey` from `SaleDate`:
   ```
   (DT_I4)(YEAR(SaleDate) * 10000 + MONTH(SaleDate) * 100 + DAY(SaleDate))
   ```

4. For any "no match" outputs from the 4 lookups → **Derived Column** to default the key to `-1`
   (the "Unknown" member seeded in the DW script), then **Union All** back with the matched rows.

5. **OLE DB Destination** → `FactSales` table (fast load / bulk insert enabled for performance)

---

## Control Flow (Package Orchestration)

Create a master package `Master.dtsx` with **Execute Package Task** for each of the 6,
connected with **Precedence Constraints**:

```
DimDate ─┐
DimProduct ─┤
DimStore ───┼──► DimEmployee ──► DimCustomer ──► FactSales
DimStore ───┘         (needs         (independent)   (needs ALL
                       StoreKey)                       dim keys)
```

- `DimDate`, `DimProduct`, `DimStore` can run in parallel (no dependencies between them)
- `DimEmployee` waits for `DimStore` (needs `StoreKey` for its lookup)
- `DimCustomer` can run in parallel with the above (independent)
- `FactSales` waits for **all 5** to complete (needs every dimension's surrogate keys)

Use **"Success"** precedence constraints (green arrows) between each Execute Package Task.

---

## Validation queries (after first full run)

```sql
USE RetailDW;

SELECT COUNT(*) FROM FactSales;
SELECT COUNT(*) FROM DimCustomer WHERE IsCurrent = 1;

-- Sanity check: any fact rows pointing to the "Unknown" member (-1)?
-- If so, investigate why that dimension lookup failed to match.
SELECT * FROM FactSales WHERE ProductKey = -1 OR StoreKey = -1 OR EmployeeKey = -1 OR CustomerKey = -1;
```

## Testing SCD Type 2
```sql
-- Simulate a customer moving city (in RetailSource)
UPDATE Customers SET City = 'New Cairo' WHERE CustomerID = 1;
```
Re-run `DimCustomer.dtsx` and verify: the old row now has `EndDate` set and `IsCurrent = 0`,
and a new row exists for `CustomerID = 1` with the new `City` and `IsCurrent = 1`.

-- ============================================================
-- MERGE statements - run as Execute SQL Task after each
-- Data Flow loads its staging table
-- ============================================================
USE RetailDW;
GO

-- ------------------------------------------------------------
-- MERGE: DimProduct (SCD Type 1)
-- ------------------------------------------------------------
MERGE DimProduct AS target
USING StagingProduct AS source
ON target.ProductID = source.ProductID
WHEN MATCHED AND (
    target.ProductName <> source.ProductName OR
    target.Category    <> source.Category OR
    target.UnitPrice   <> source.UnitPrice
) THEN
    UPDATE SET ProductName = source.ProductName,
               Category    = source.Category,
               UnitPrice   = source.UnitPrice,
               ETL_UpdateDate = SYSDATETIME()
WHEN NOT MATCHED BY TARGET THEN
    INSERT (ProductID, ProductName, Category, UnitPrice)
    VALUES (source.ProductID, source.ProductName, source.Category, source.UnitPrice);
GO

-- ------------------------------------------------------------
-- MERGE: DimStore (SCD Type 1)
-- ------------------------------------------------------------
MERGE DimStore AS target
USING StagingStore AS source
ON target.StoreID = source.StoreID
WHEN MATCHED AND (
    target.StoreName <> source.StoreName OR
    target.City       <> source.City OR
    target.Region     <> source.Region
) THEN
    UPDATE SET StoreName = source.StoreName,
               City       = source.City,
               Region     = source.Region,
               ETL_UpdateDate = SYSDATETIME()
WHEN NOT MATCHED BY TARGET THEN
    INSERT (StoreID, StoreName, City, Region)
    VALUES (source.StoreID, source.StoreName, source.City, source.Region);
GO

-- ------------------------------------------------------------
-- MERGE: DimEmployee (SCD Type 1)
-- StoreKey is resolved here via a JOIN to DimStore - no SSIS
-- Lookup transformation needed.
-- ------------------------------------------------------------
MERGE DimEmployee AS target
USING (
    SELECT se.EmployeeID, se.EmployeeName, se.Position, ds.StoreKey
    FROM StagingEmployee se
    JOIN DimStore ds ON se.StoreID = ds.StoreID
) AS source
ON target.EmployeeID = source.EmployeeID
WHEN MATCHED AND (
    target.EmployeeName <> source.EmployeeName OR
    target.Position      <> source.Position OR
    target.StoreKey       <> source.StoreKey
) THEN
    UPDATE SET EmployeeName = source.EmployeeName,
               Position      = source.Position,
               StoreKey      = source.StoreKey,
               ETL_UpdateDate = SYSDATETIME()
WHEN NOT MATCHED BY TARGET THEN
    INSERT (EmployeeID, EmployeeName, Position, StoreKey)
    VALUES (source.EmployeeID, source.EmployeeName, source.Position, source.StoreKey);
GO

-- ------------------------------------------------------------
-- DimCustomer (SCD Type 2) - two-step set-based approach
-- Step 1: expire current rows whose tracked attributes changed
-- ------------------------------------------------------------
UPDATE dc
SET EndDate = SYSDATETIME(), IsCurrent = 0
FROM DimCustomer dc
JOIN StagingCustomer sc ON dc.CustomerID = sc.CustomerID AND dc.IsCurrent = 1
WHERE dc.Email <> sc.Email
   OR dc.City  <> sc.City
   OR ISNULL(dc.Phone,'') <> ISNULL(sc.Phone,'');

-- Step 2: insert new versions - covers both brand-new customers
-- AND customers whose current row was just expired above
-- (LEFT JOIN finds no IsCurrent=1 row for either case)
INSERT INTO DimCustomer (CustomerID, CustomerName, Email, City, Phone, StartDate, EndDate, IsCurrent)
SELECT sc.CustomerID, sc.CustomerName, sc.Email, sc.City, sc.Phone, SYSDATETIME(), NULL, 1
FROM StagingCustomer sc
LEFT JOIN DimCustomer dc ON sc.CustomerID = dc.CustomerID AND dc.IsCurrent = 1
WHERE dc.CustomerKey IS NULL;
GO

-- ============================================================
-- Test Script - simulates real-world changes on RetailSource
-- Run this, then run Master.dtsx, then run the verification
-- queries at the bottom to confirm the pipeline behaved correctly.
-- ============================================================



-- =================================================================
-- Please double-check the INSERT and UPDATE statements.		   =	
-- Ensure that all referenced IDs exist in their corresponding     =
-- dimension or source tables before inserting or updating data.   =
-- Also, verify the data in the RetailDW database.				   =
-- =================================================================

USE RetailSource;
GO

-- ------------------------------------------------------------
-- 1. INSERT: brand new product (tests DimProduct new-row path)
-- ------------------------------------------------------------
INSERT INTO Products (ProductName, Category, UnitPrice)
VALUES ('Mechanical Keyboard', 'Electronics', 950.00);

-- ------------------------------------------------------------
-- 2. UPDATE: existing product price change (tests DimProduct SCD1 update)
-- ------------------------------------------------------------
UPDATE Products SET UnitPrice = 280.00 WHERE ProductID = 1; -- Wireless Mouse

-- ------------------------------------------------------------
-- 3. INSERT: brand new store (tests DimStore new-row path)
-- ------------------------------------------------------------
INSERT INTO Stores (StoreName, City, Region)
VALUES ('Tanta Branch', 'Tanta', 'Delta');

-- ------------------------------------------------------------
-- 4. INSERT: new employee at the new store (tests DimEmployee,
--    also confirms the StoreKey JOIN in the MERGE resolves correctly)
-- ------------------------------------------------------------
INSERT INTO Employees (EmployeeName, Position, StoreID)
VALUES ('Laila Mostafa', 'Sales Rep', 4);

-- ------------------------------------------------------------
-- 5. INSERT: brand new customer (tests DimCustomer new-row path)
-- ------------------------------------------------------------
INSERT INTO Customers (CustomerName, Email, City, Phone)
VALUES ('Hana Adel', 'hana.a@email.com', 'Giza', '01099998888');

-- ------------------------------------------------------------
-- 6. UPDATE: existing customer moves city (tests DimCustomer SCD Type 2 —
--    should create a NEW row with IsCurrent=1 and expire the old one)
-- ------------------------------------------------------------
UPDATE Customers SET City = 'New Cairo' WHERE CustomerID = 1; -- Karim Fathy

-- ------------------------------------------------------------
-- 7. INSERT: new sales transactions referencing both old and new
--    dimension members (tests FactSales end-to-end, including the
--    Lookup against the newly inserted Product/Store/Employee/Customer)
-- ------------------------------------------------------------
INSERT INTO Sales (ProductID, StoreID, EmployeeID, CustomerID, SaleDate, Quantity, UnitPrice) VALUES
(6, 4, 5, 4, '2026-07-29', 1, 950.00),  -- new product/store/employee/customer, all in one row
(1, 1, 1, 1, '2026-07-29', 3, 280.00);  -- existing entities, updated price
GO


-- ============================================================
-- Now run Master.dtsx in Visual Studio, then run these
-- verification queries against RetailDW:
-- ============================================================

USE RetailDW;
GO

-- 1. New product should exist with correct price
SELECT * FROM DimProduct WHERE ProductID = 6;

-- 2. Price update should reflect the new value AND ETL_UpdateDate changed
SELECT * FROM DimProduct WHERE ProductID = 1;

-- 3. New store should exist
SELECT * FROM DimStore WHERE StoreID = 4;

-- 4. New employee should exist, correctly linked to the new store's StoreKey
SELECT e.*, s.StoreName
FROM DimEmployee e
JOIN DimStore s ON e.StoreKey = s.StoreKey
WHERE e.EmployeeID = 5;

-- 5. New customer should exist
SELECT * FROM DimCustomer WHERE CustomerID = 4;

-- 6. SCD Type 2 check: customer 1 should now have TWO rows —
--    one expired (IsCurrent=0, EndDate set) and one current (IsCurrent=1, City='New Cairo')
SELECT * FROM DimCustomer WHERE CustomerID = 1 ORDER BY StartDate;

-- 7. Both new sales should be in FactSales with correct surrogate keys
--    (no -1 "Unknown" keys expected here)
SELECT TOP 5 * FROM FactSales ORDER BY SalesKey DESC;

-- 8. Sanity check: no fact rows pointing to "Unknown" members
SELECT * FROM FactSales WHERE ProductKey=-1 OR StoreKey=-1 OR EmployeeKey=-1 OR CustomerKey=-1;
GO

-- ============================================================
-- Analytical Queries - Retail Data Warehouse (SSIS project)
-- Sample business insights derived from FactSales (Star Schema)
-- ============================================================

USE RetailDW;
GO


-- ------------------------------------------------------------
-- Query 1: Total sales and revenue by district
-- Shows which store locations generate the most revenue.
-- ------------------------------------------------------------
SELECT ds.City, ds.Region, COUNT(*) AS TransactionCount,
       SUM(f.TotalAmount) AS TotalRevenue,
       CAST(AVG(f.TotalAmount) AS DECIMAL(14,2)) AS AvgOrderValue
FROM FactSales f
JOIN DimStore ds ON f.StoreKey = ds.StoreKey
GROUP BY ds.City, ds.Region
ORDER BY TotalRevenue DESC;
-- Result: one row per city, ordered by total revenue generated.
-- Highest TotalRevenue = the store location driving the most sales.


-- ------------------------------------------------------------
-- Query 2: Best-selling product categories
-- Shows which product categories move the most units and revenue.
-- ------------------------------------------------------------
SELECT dp.Category, SUM(f.Quantity) AS UnitsSold,
       SUM(f.TotalAmount) AS TotalRevenue,
       CAST(AVG(f.UnitPrice) AS DECIMAL(10,2)) AS AvgUnitPrice
FROM FactSales f
JOIN DimProduct dp ON f.ProductKey = dp.ProductKey
GROUP BY dp.Category
ORDER BY TotalRevenue DESC;
-- Result: product categories ranked by revenue, with total units
-- sold and average unit price for a quick market-mix view.


-- ------------------------------------------------------------
-- Query 3: Top-performing employees
-- Shows which employees closed the most sales and revenue,
-- useful for performance tracking / incentive planning.
-- ------------------------------------------------------------
SELECT de.EmployeeName, ds.StoreName, COUNT(*) AS SalesCount,
       SUM(f.TotalAmount) AS TotalRevenue
FROM FactSales f
JOIN DimEmployee de ON f.EmployeeKey = de.EmployeeKey
JOIN DimStore ds ON de.StoreKey = ds.StoreKey
GROUP BY de.EmployeeName, ds.StoreName
ORDER BY TotalRevenue DESC;
-- Result: employees ranked by total revenue generated, descending
-- (top row = highest-performing employee).


-- ------------------------------------------------------------
-- Query 4: Monthly sales trend
-- Shows how revenue moves over time, using DimDate.
-- ------------------------------------------------------------
SELECT dd.Year, dd.Month, dd.MonthName,
       COUNT(*) AS TransactionCount,
       SUM(f.TotalAmount) AS TotalRevenue
FROM FactSales f
JOIN DimDate dd ON f.DateKey = dd.DateKey
GROUP BY dd.Year, dd.Month, dd.MonthName
ORDER BY dd.Year, dd.Month;
-- Result: one row per calendar month present in the data, in
-- chronological order - useful for spotting seasonal trends.


-- ------------------------------------------------------------
-- Query 5: Customer purchase history (current profile only)
-- Joins FactSales to the CURRENT version of each customer via
-- DimCustomer's SCD Type 2 flag, showing total spend per customer.
-- ------------------------------------------------------------
SELECT dc.CustomerName, dc.City AS CurrentCity, COUNT(*) AS OrdersCount,
       SUM(f.TotalAmount) AS TotalSpend
FROM FactSales f
JOIN DimCustomer dc ON f.CustomerKey = dc.CustomerKey
WHERE dc.IsCurrent = 1
GROUP BY dc.CustomerName, dc.City
ORDER BY TotalSpend DESC;
-- Result: customers ranked by lifetime spend, showing their
-- CURRENT city (not the city they lived in when each sale happened -
-- see Query 6 for the historically-accurate version).


-- ------------------------------------------------------------
-- Query 6: Sales attributed to the customer's city AT THE TIME
-- OF PURCHASE (true SCD Type 2 usage - demonstrates why history
-- tracking matters: a customer's city may have been different
-- when a past sale occurred vs. their current city).
-- ------------------------------------------------------------
SELECT dc.City AS CityAtTimeOfSale, COUNT(*) AS TransactionCount,
       SUM(f.TotalAmount) AS TotalRevenue
FROM FactSales f
JOIN DimCustomer dc ON f.CustomerKey = dc.CustomerKey
GROUP BY dc.City
ORDER BY TotalRevenue DESC;
-- Result: revenue grouped by whatever city was CURRENT on
-- DimCustomer at the moment each FactSales row was loaded -
-- this is the whole point of keeping SCD2 history instead of
-- overwriting the customer's city in place.

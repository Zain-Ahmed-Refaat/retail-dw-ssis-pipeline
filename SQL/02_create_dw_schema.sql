-- ============================================================
-- RetailDW - Star Schema Data Warehouse
-- Target database SSIS packages will load into
-- ============================================================

CREATE DATABASE RetailDW;
GO
USE RetailDW;
GO

-- ============================================================
-- DimDate - standard date dimension
-- ============================================================
CREATE TABLE DimDate (
    DateKey       INT PRIMARY KEY,       -- YYYYMMDD
    FullDate      DATE NOT NULL,
    Day           INT NOT NULL,
    Month         INT NOT NULL,
    MonthName     VARCHAR(20) NOT NULL,
    Quarter       INT NOT NULL,
    Year          INT NOT NULL,
    DayOfWeek     VARCHAR(10) NOT NULL
);
GO

-- ============================================================
-- DimProduct - SCD Type 1 (overwrite on change)
-- ============================================================
CREATE TABLE DimProduct (
    ProductKey    INT IDENTITY(1,1) PRIMARY KEY,
    ProductID     INT NOT NULL UNIQUE,      -- business key from source
    ProductName   VARCHAR(100) NOT NULL,
    Category      VARCHAR(50) NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL,
    ETL_LoadDate  DATETIME2 DEFAULT SYSDATETIME(),
    ETL_UpdateDate DATETIME2 DEFAULT SYSDATETIME()
);
GO

-- ============================================================
-- DimStore - SCD Type 1
-- ============================================================
CREATE TABLE DimStore (
    StoreKey      INT IDENTITY(1,1) PRIMARY KEY,
    StoreID       INT NOT NULL UNIQUE,
    StoreName     VARCHAR(100) NOT NULL,
    City          VARCHAR(50) NOT NULL,
    Region        VARCHAR(50) NOT NULL,
    ETL_LoadDate  DATETIME2 DEFAULT SYSDATETIME(),
    ETL_UpdateDate DATETIME2 DEFAULT SYSDATETIME()
);
GO

-- ============================================================
-- DimEmployee - SCD Type 1
-- ============================================================
CREATE TABLE DimEmployee (
    EmployeeKey   INT IDENTITY(1,1) PRIMARY KEY,
    EmployeeID    INT NOT NULL UNIQUE,
    EmployeeName  VARCHAR(100) NOT NULL,
    Position      VARCHAR(50) NOT NULL,
    StoreKey      INT NOT NULL FOREIGN KEY REFERENCES DimStore(StoreKey),
    ETL_LoadDate  DATETIME2 DEFAULT SYSDATETIME(),
    ETL_UpdateDate DATETIME2 DEFAULT SYSDATETIME()
);
GO

-- ============================================================
-- DimCustomer - SCD Type 2 (full history tracking)
-- ============================================================
CREATE TABLE DimCustomer (
    CustomerKey   INT IDENTITY(1,1) PRIMARY KEY,
    CustomerID    INT NOT NULL,              -- business key (repeats across versions)
    CustomerName  VARCHAR(100) NOT NULL,
    Email         VARCHAR(100) NOT NULL,
    City          VARCHAR(50) NOT NULL,
    Phone         VARCHAR(20) NULL,
    StartDate     DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    EndDate       DATETIME2 NULL,            -- NULL = current version
    IsCurrent     BIT NOT NULL DEFAULT 1
);
GO
CREATE INDEX IX_DimCustomer_BusinessKey ON DimCustomer(CustomerID, IsCurrent);
GO

-- ============================================================
-- FactSales
-- ============================================================
CREATE TABLE FactSales (
    SalesKey      BIGINT IDENTITY(1,1) PRIMARY KEY,
    SaleID        INT NOT NULL UNIQUE,          -- business key from source (supports re-run/idempotency)
    DateKey       INT NOT NULL FOREIGN KEY REFERENCES DimDate(DateKey),
    ProductKey    INT NOT NULL FOREIGN KEY REFERENCES DimProduct(ProductKey),
    StoreKey      INT NOT NULL FOREIGN KEY REFERENCES DimStore(StoreKey),
    EmployeeKey   INT NOT NULL FOREIGN KEY REFERENCES DimEmployee(EmployeeKey),
    CustomerKey   INT NOT NULL FOREIGN KEY REFERENCES DimCustomer(CustomerKey),
    Quantity      INT NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL,
    TotalAmount   DECIMAL(14,2) NOT NULL,
    ETL_LoadDate  DATETIME2 DEFAULT SYSDATETIME()
);
GO
CREATE INDEX IX_FactSales_DateKey ON FactSales(DateKey);
GO

-- ============================================================
-- Populate DimDate (2024-2027) - run once
-- ============================================================
DECLARE @StartDate DATE = '2024-01-01';
DECLARE @EndDate   DATE = '2027-12-31';

WHILE @StartDate <= @EndDate
BEGIN
    INSERT INTO DimDate (DateKey, FullDate, Day, Month, MonthName, Quarter, Year, DayOfWeek)
    VALUES (
        CONVERT(INT, FORMAT(@StartDate, 'yyyyMMdd')),
        @StartDate, DAY(@StartDate), MONTH(@StartDate), DATENAME(MONTH, @StartDate),
        DATEPART(QUARTER, @StartDate), YEAR(@StartDate), DATENAME(WEEKDAY, @StartDate)
    );
    SET @StartDate = DATEADD(DAY, 1, @StartDate);
END
GO

-- ============================================================
-- Seed a placeholder "Unknown" member per dimension (best practice:
-- prevents FK failures in FactSales if a lookup ever fails to match)
-- ============================================================
SET IDENTITY_INSERT DimProduct ON;
INSERT INTO DimProduct (ProductKey, ProductID, ProductName, Category, UnitPrice) VALUES (-1, -1, 'Unknown', 'Unknown', 0);
SET IDENTITY_INSERT DimProduct OFF;

SET IDENTITY_INSERT DimStore ON;
INSERT INTO DimStore (StoreKey, StoreID, StoreName, City, Region) VALUES (-1, -1, 'Unknown', 'Unknown', 'Unknown');
SET IDENTITY_INSERT DimStore OFF;

SET IDENTITY_INSERT DimEmployee ON;
INSERT INTO DimEmployee (EmployeeKey, EmployeeID, EmployeeName, Position, StoreKey) VALUES (-1, -1, 'Unknown', 'Unknown', -1);
SET IDENTITY_INSERT DimEmployee OFF;

SET IDENTITY_INSERT DimCustomer ON;
INSERT INTO DimCustomer (CustomerKey, CustomerID, CustomerName, Email, City, Phone, StartDate, EndDate, IsCurrent)
VALUES (-1, -1, 'Unknown', 'unknown@email.com', 'Unknown', NULL, '1900-01-01', NULL, 1);
SET IDENTITY_INSERT DimCustomer OFF;
GO

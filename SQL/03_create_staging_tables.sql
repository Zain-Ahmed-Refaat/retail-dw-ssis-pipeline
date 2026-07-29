-- ============================================================
-- Staging tables in RetailDW - landing zone for raw extracts
-- ============================================================

USE RetailDW;
GO

CREATE TABLE StagingProduct (
    ProductID     INT NOT NULL,
    ProductName   VARCHAR(100) COLLATE Arabic_CI_AS NOT NULL,
    Category      VARCHAR(50)  COLLATE Arabic_CI_AS NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL
);
GO

CREATE TABLE StagingStore (
    StoreID       INT NOT NULL,
    StoreName     VARCHAR(100) COLLATE Arabic_CI_AS NOT NULL,
    City          VARCHAR(50)  COLLATE Arabic_CI_AS NOT NULL,
    Region        VARCHAR(50)  COLLATE Arabic_CI_AS NOT NULL
);
GO

CREATE TABLE StagingEmployee (
    EmployeeID    INT NOT NULL,
    EmployeeName  VARCHAR(100) COLLATE Arabic_CI_AS NOT NULL,
    Position      VARCHAR(50)  COLLATE Arabic_CI_AS NOT NULL,
    StoreID       INT NOT NULL
);
GO

CREATE TABLE StagingCustomer (
    CustomerID    INT NOT NULL,
    CustomerName  VARCHAR(100) COLLATE Arabic_CI_AS NOT NULL,
    Email         VARCHAR(100) COLLATE Arabic_CI_AS NOT NULL,
    City          VARCHAR(50)  COLLATE Arabic_CI_AS NOT NULL,
    Phone         VARCHAR(20)  NULL
);
GO

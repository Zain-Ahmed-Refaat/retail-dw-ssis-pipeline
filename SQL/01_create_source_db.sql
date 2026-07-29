-- ============================================================
-- RetailSource - Simulated OLTP source database
-- This represents the "operational" system SSIS will extract from
-- ============================================================

CREATE DATABASE RetailSource;
GO
USE RetailSource;
GO

CREATE TABLE Products (
    ProductID     INT IDENTITY(1, 1) PRIMARY KEY,
    ProductName   VARCHAR(100) NOT NULL,
    Category      VARCHAR(50) NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL,
    LastModified  DATETIME2 DEFAULT SYSDATETIME()
);
GO

CREATE TABLE Stores (
    StoreID       INT IDENTITY(1, 1) PRIMARY KEY,
    StoreName     VARCHAR(100) NOT NULL,
    City          VARCHAR(50) NOT NULL,
    Region        VARCHAR(50) NOT NULL,
    LastModified  DATETIME2 DEFAULT SYSDATETIME()
);
GO

CREATE TABLE Employees (
    EmployeeID    INT IDENTITY(1, 1) PRIMARY KEY,
    EmployeeName  VARCHAR(100) NOT NULL,
    Position      VARCHAR(50) NOT NULL,
    StoreID       INT NOT NULL FOREIGN KEY REFERENCES Stores(StoreID),
    LastModified  DATETIME2 DEFAULT SYSDATETIME()
);
GO

-- Customers table intentionally includes attributes that will be
-- tracked historically (City, Email) -> source for SCD Type 2 in DimCustomer
CREATE TABLE Customers (
    CustomerID    INT IDENTITY(1, 1) PRIMARY KEY,
    CustomerName  VARCHAR(100) NOT NULL,
    Email         VARCHAR(100) NOT NULL,
    City          VARCHAR(50) NOT NULL,
    Phone         VARCHAR(20) NULL,
    LastModified  DATETIME2 DEFAULT SYSDATETIME()
);
GO

CREATE TABLE Sales (
    SaleID        INT IDENTITY(1,1) PRIMARY KEY,
    ProductID     INT NOT NULL FOREIGN KEY REFERENCES Products(ProductID),
    StoreID       INT NOT NULL FOREIGN KEY REFERENCES Stores(StoreID),
    EmployeeID    INT NOT NULL FOREIGN KEY REFERENCES Employees(EmployeeID),
    CustomerID    INT NOT NULL FOREIGN KEY REFERENCES Customers(CustomerID),
    SaleDate      DATE NOT NULL,
    Quantity      INT NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL,
    TotalAmount   AS (Quantity * UnitPrice) PERSISTED
);
GO

-- ============================================================
-- Sample data
-- ============================================================
INSERT INTO Products (ProductName, Category, UnitPrice) VALUES
('Wireless Mouse', 'Electronics', 250.00),
('Office Chair', 'Furniture', 1800.00),
('LED Desk Lamp', 'Electronics', 400.00),
('Notebook Set', 'Stationery', 60.00),
('Bluetooth Speaker', 'Electronics', 650.00);

INSERT INTO Stores (StoreName, City, Region) VALUES
('Nasr City Branch', 'Cairo', 'Greater Cairo'),
('Maadi Branch', 'Cairo', 'Greater Cairo'),
('Alexandria Branch', 'Alexandria', 'Delta');

INSERT INTO Employees (EmployeeName, Position, StoreID) VALUES
('Ahmed Salah', 'Sales Rep', 1),
('Khaled Ahmed', 'Store Manager', 1),
('Youssef Adel', 'Sales Rep', 2),
('Nour Hassan', 'Sales Rep', 3);

INSERT INTO Customers (CustomerName, Email, City, Phone) VALUES
('Karim Fathy', 'karim.f@email.com', 'Cairo', '01011112222'),
('Sara Ibrahim', 'sara.i@email.com', 'Giza', '01033334444'),
('Omar Tarek', 'omar.t@email.com', 'Alexandria', '01055556666');

INSERT INTO Sales (ProductID, StoreID, EmployeeID, CustomerID, SaleDate, Quantity, UnitPrice) VALUES
(1, 1, 1, 1, '2026-07-01', 2, 250.00),
(2, 1, 2, 2, '2026-07-02', 1, 1800.00),
(3, 2, 3, 1, '2026-07-03', 3, 400.00),
(4, 3, 4, 3, '2026-07-04', 5, 60.00),
(5, 1, 1, 2, '2026-07-05', 1, 650.00);
GO

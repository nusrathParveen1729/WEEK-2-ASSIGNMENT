-- RETAIL_PROJECT_FINAL.SQL
-- =====================================
-- DROP OLD TABLES
-- =====================================
DROP TABLE IF EXISTS OrderDetails;
DROP TABLE IF EXISTS Orders;
DROP TABLE IF EXISTS Products;
DROP TABLE IF EXISTS Customers;

-- =====================================
-- 1) Customers
-- =====================================
CREATE TABLE Customers (
    CustomerID INTEGER PRIMARY KEY AUTOINCREMENT,
    CustomerName TEXT UNIQUE,
    Region TEXT
);

-- =====================================
-- 2) Products
-- =====================================
CREATE TABLE Products (
    ProductID INTEGER PRIMARY KEY AUTOINCREMENT,
    SKU TEXT UNIQUE,
    STYLE TEXT,
    SIZE TEXT,
    UnitPrice REAL
);

-- =====================================
-- 3) Orders
-- Uses original RawSales.`INDEX` as OrderID
-- =====================================
CREATE TABLE Orders (
    OrderID INTEGER PRIMARY KEY,
    OrderDate TEXT,
    CustomerID INTEGER,
    FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID)
);

-- =====================================
-- 4) OrderDetails
-- =====================================
CREATE TABLE OrderDetails (
    OrderDetailID INTEGER PRIMARY KEY AUTOINCREMENT,
    OrderID INTEGER,
    ProductID INTEGER,
    Quantity INTEGER,
    UnitPrice REAL,
    TotalAmount REAL,
    FOREIGN KEY (OrderID) REFERENCES Orders(OrderID),
    FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);

-- =====================================
-- 5) Populate Customers & Products from RawSales
-- =====================================

-- Customers
INSERT OR IGNORE INTO Customers (CustomerName, Region)
SELECT DISTINCT CUSTOMER, NULL
FROM RawSales
WHERE CUSTOMER IS NOT NULL AND TRIM(CUSTOMER) <> '';

-- Products
INSERT OR IGNORE INTO Products (SKU, STYLE, SIZE, UnitPrice)
SELECT DISTINCT SKU, STYLE, SIZE, RATE
FROM RawSales
WHERE SKU IS NOT NULL AND TRIM(SKU) <> '';

-- =====================================
-- 6) Populate Orders (MUST include OrderID)
-- =====================================
INSERT INTO Orders (OrderID, OrderDate, CustomerID)
SELECT
    CAST(`INDEX` AS INTEGER) AS OrderID,
    DATE,
    (SELECT CustomerID FROM Customers WHERE Customers.CustomerName = RawSales.CUSTOMER)
FROM RawSales
WHERE `INDEX` IS NOT NULL;

-- =====================================
-- 7) Populate OrderDetails
-- Fix: escape `INDEX`
-- =====================================
INSERT INTO OrderDetails (OrderID, ProductID, Quantity, UnitPrice, TotalAmount)
SELECT
    CAST(RawSales.`INDEX` AS INTEGER) AS OrderID,
    (SELECT ProductID FROM Products WHERE Products.SKU = RawSales.SKU LIMIT 1) AS ProductID,
    COALESCE(PCS, 0) AS Quantity,
    COALESCE(RATE, (SELECT UnitPrice FROM Products WHERE Products.SKU = RawSales.SKU LIMIT 1)) AS UnitPrice,
    COALESCE(GROSS_AMT, (COALESCE(PCS,0) * COALESCE(RATE,0))) AS TotalAmount
FROM RawSales
WHERE RawSales.SKU IS NOT NULL
  AND RawSales.`INDEX` IS NOT NULL;

-- =====================================
-- 8) Verification Queries
-- =====================================
SELECT COUNT(*) AS TotalCustomers FROM Customers;
SELECT COUNT(*) AS TotalProducts FROM Products;
SELECT COUNT(*) AS TotalOrders FROM Orders;
SELECT COUNT(*) AS TotalOrderDetails FROM OrderDetails;

SELECT * FROM Customers LIMIT 20;
SELECT * FROM Products LIMIT 20;
SELECT * FROM Orders LIMIT 20;
SELECT * FROM OrderDetails LIMIT 20;

-- =====================================
-- 9) ANALYTICAL QUERIES
-- =====================================

-- A) Top-selling product by month
SELECT
    strftime('%Y-%m', date(Orders.OrderDate)) AS Month,
    Products.STYLE AS Product,
    SUM(OrderDetails.Quantity) AS TotalQuantity
FROM OrderDetails
JOIN Orders ON OrderDetails.OrderID = Orders.OrderID
JOIN Products ON OrderDetails.ProductID = Products.ProductID
WHERE Products.STYLE IS NOT NULL AND Products.STYLE <> 'SHIPPING'
GROUP BY Month, Products.ProductID
ORDER BY Month, TotalQuantity DESC;

-- B) Monthly revenue by product
SELECT
    strftime('%Y-%m', date(Orders.OrderDate)) AS Month,
    Products.STYLE AS Product,
    SUM(COALESCE(OrderDetails.TotalAmount, OrderDetails.Quantity * OrderDetails.UnitPrice)) AS TotalRevenue
FROM OrderDetails
JOIN Orders ON OrderDetails.OrderID = Orders.OrderID
JOIN Products ON OrderDetails.ProductID = Products.ProductID
WHERE Products.STYLE IS NOT NULL AND Products.STYLE <> 'SHIPPING'
GROUP BY Month, Products.ProductID
ORDER BY Month, TotalRevenue DESC;

-- C) Best customers (Top spenders)
SELECT
    Customers.CustomerName,
    ROUND(SUM(COALESCE(OrderDetails.TotalAmount, OrderDetails.Quantity * OrderDetails.UnitPrice)),2) AS TotalSpent,
    COUNT(DISTINCT Orders.OrderID) AS OrdersCount
FROM OrderDetails
JOIN Orders ON OrderDetails.OrderID = Orders.OrderID
JOIN Customers ON Orders.CustomerID = Customers.CustomerID
GROUP BY Customers.CustomerID
ORDER BY TotalSpent DESC
LIMIT 50;

-- D) Region-wise sales
SELECT
    COALESCE(Customers.Region, 'Unknown') AS Region,
    ROUND(SUM(COALESCE(OrderDetails.TotalAmount, OrderDetails.Quantity * OrderDetails.UnitPrice)),2) AS TotalRevenue,
    COUNT(DISTINCT Orders.OrderID) AS NumOrders
FROM OrderDetails
JOIN Orders ON OrderDetails.OrderID = Orders.OrderID
JOIN Customers ON Orders.CustomerID = Customers.CustomerID
GROUP BY Region
ORDER BY TotalRevenue DESC;

-- E) Most frequently purchased products
SELECT
    Products.STYLE AS Product,
    COUNT(*) AS TimesPurchased,
    SUM(OrderDetails.Quantity) AS TotalQuantity
FROM OrderDetails
JOIN Products ON OrderDetails.ProductID = Products.ProductID
WHERE Products.STYLE IS NOT NULL AND Products.STYLE <> 'SHIPPING'
GROUP BY Products.ProductID
ORDER BY TimesPurchased DESC
LIMIT 50;

-- F) Average Order Value (AOV)
SELECT
    ROUND(AVG(TotalPerOrder),2) AS AverageOrderValue
FROM (
    SELECT Orders.OrderID,
           SUM(COALESCE(OrderDetails.TotalAmount, OrderDetails.Quantity * OrderDetails.UnitPrice)) AS TotalPerOrder
    FROM Orders
    JOIN OrderDetails ON Orders.OrderID = OrderDetails.OrderID
    GROUP BY Orders.OrderID
);

-- G) Monthly Revenue Growth %
WITH MonthlySales AS (
    SELECT
        strftime('%Y-%m', date(Orders.OrderDate)) AS Month,
        SUM(COALESCE(OrderDetails.TotalAmount, OrderDetails.Quantity * OrderDetails.UnitPrice)) AS TotalSales
    FROM Orders
    JOIN OrderDetails ON Orders.OrderID = OrderDetails.OrderID
    GROUP BY Month
),
SalesWithLag AS (
    SELECT
        Month,
        TotalSales,
        LAG(TotalSales,1) OVER (ORDER BY Month) AS PrevMonthSales
    FROM MonthlySales
)
SELECT
    Month,
    TotalSales,
    ROUND(((TotalSales - PrevMonthSales) / PrevMonthSales) * 100.0, 2) AS GrowthPercentage
FROM SalesWithLag
ORDER BY Month;



SELECT 
    strftime('%Y-%m', O.OrderDate) AS Month,
    P.STYLE AS Product,
    SUM(OD.Quantity) AS TotalQuantity
FROM OrderDetails OD
JOIN Orders O ON OD.OrderID = O.OrderID
JOIN Products P ON OD.ProductID = P.ProductID
WHERE P.STYLE IS NOT NULL AND P.STYLE <> 'SHIPPING'
GROUP BY Month, P.ProductID
ORDER BY Month, TotalQuantity DESC;



SELECT
    strftime('%Y-%m', O.OrderDate) AS Month,
    P.STYLE AS Product,
    SUM(COALESCE(OD.TotalAmount, OD.Quantity * OD.UnitPrice)) AS TotalRevenue
FROM OrderDetails OD
JOIN Orders O ON OD.OrderID = O.OrderID
JOIN Products P ON OD.ProductID = P.ProductID
WHERE P.STYLE IS NOT NULL AND P.STYLE <> 'SHIPPING'
GROUP BY Month, P.ProductID
ORDER BY Month, TotalRevenue DESC;



SELECT
    C.CustomerName,
    ROUND(SUM(COALESCE(OD.TotalAmount, OD.Quantity * OD.UnitPrice)), 2) AS TotalSpent,
    COUNT(DISTINCT O.OrderID) AS OrdersCount
FROM OrderDetails OD
JOIN Orders O ON OD.OrderID = O.OrderID
JOIN Customers C ON O.CustomerID = C.CustomerID
GROUP BY C.CustomerID
ORDER BY TotalSpent DESC
LIMIT 50;



SELECT
    COALESCE(C.Region, 'Unknown') AS Region,
    ROUND(SUM(COALESCE(OD.TotalAmount, OD.Quantity * OD.UnitPrice)), 2) AS TotalRevenue,
    COUNT(DISTINCT O.OrderID) AS NumOrders
FROM OrderDetails OD
JOIN Orders O ON OD.OrderID = O.OrderID
JOIN Customers C ON O.CustomerID = C.CustomerID
GROUP BY Region
ORDER BY TotalRevenue DESC;


SELECT
    P.STYLE AS Product,
    COUNT(*) AS TimesPurchased,
    SUM(OD.Quantity) AS TotalQuantity
FROM OrderDetails OD
JOIN Products P ON OD.ProductID = P.ProductID
WHERE P.STYLE IS NOT NULL AND P.STYLE <> 'SHIPPING'
GROUP BY P.ProductID
ORDER BY TimesPurchased DESC
LIMIT 50;



SELECT
    ROUND(AVG(TotalPerOrder), 2) AS AverageOrderValue
FROM (
    SELECT 
        O.OrderID,
        SUM(COALESCE(OD.TotalAmount, OD.Quantity * OD.UnitPrice)) AS TotalPerOrder
    FROM Orders O
    JOIN OrderDetails OD ON O.OrderID = OD.OrderID
    GROUP BY O.OrderID
);



WITH MonthlySales AS (
    SELECT
        strftime('%Y-%m', O.OrderDate) AS Month,
        SUM(COALESCE(OD.TotalAmount, OD.Quantity * OD.UnitPrice)) AS TotalSales
    FROM Orders O
    JOIN OrderDetails OD ON O.OrderID = OD.OrderID
    GROUP BY Month
),
SalesWithLag AS (
    SELECT
        Month,
        TotalSales,
        LAG(TotalSales, 1) OVER (ORDER BY Month) AS PrevMonthSales
    FROM MonthlySales
)
SELECT
    Month,
    TotalSales,
    ROUND(((TotalSales - PrevMonthSales) / PrevMonthSales) * 100.0, 2) AS GrowthPercentage
FROM SalesWithLag
ORDER BY Month;



SELECT name FROM sqlite_master WHERE type='table';






SELECT 
    C.CustomerID,
    C.CustomerName,
    SUM(OD.TotalAmount) AS TotalSpend
FROM Customers C
JOIN Orders O ON C.CustomerID = O.CustomerID
JOIN OrderDetails OD ON O.OrderID = OD.OrderID
GROUP BY C.CustomerID
HAVING TotalSpend > 5000
ORDER BY TotalSpend DESC;



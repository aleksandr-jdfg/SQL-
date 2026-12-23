-- ============================================================
-- Вариант 4 — Ресторан
-- Microsoft SQL Server 2016+
-- Один файл = одна рабочая база restaurant_db
-- ============================================================

IF DB_ID(N'restaurant_db') IS NULL
    CREATE DATABASE restaurant_db;
GO

USE restaurant_db;
GO

/* ============================================================
   0. ОЧИСТКА (повторный запуск без ошибок)
   ============================================================ */
IF OBJECT_ID('dbo.trg_order_items_recalc', 'TR') IS NOT NULL
    DROP TRIGGER dbo.trg_order_items_recalc;
IF OBJECT_ID('dbo.trg_order_item_cancellation', 'TR') IS NOT NULL
    DROP TRIGGER dbo.trg_order_item_cancellation;
IF OBJECT_ID('dbo.cancel_order_item', 'P') IS NOT NULL
    DROP PROCEDURE dbo.cancel_order_item;
IF OBJECT_ID('dbo.recalc_order_total', 'P') IS NOT NULL
    DROP PROCEDURE dbo.recalc_order_total;

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_vw_menu_indexed' AND object_id = OBJECT_ID(N'dbo.vw_menu_indexed'))
    DROP INDEX IX_vw_menu_indexed ON dbo.vw_menu_indexed;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_vw_menu_category' AND object_id = OBJECT_ID(N'dbo.vw_menu_indexed'))
    DROP INDEX IX_vw_menu_category ON dbo.vw_menu_indexed;
IF OBJECT_ID('dbo.vw_menu_indexed', 'V') IS NOT NULL
    DROP VIEW dbo.vw_menu_indexed;

IF OBJECT_ID('dbo.menu_for_waiter', 'V') IS NOT NULL DROP VIEW dbo.menu_for_waiter;
IF OBJECT_ID('dbo.menu_for_manager', 'V') IS NOT NULL DROP VIEW dbo.menu_for_manager;
IF OBJECT_ID('dbo.v_avg_check_by_waiter', 'V') IS NOT NULL DROP VIEW dbo.v_avg_check_by_waiter;
IF OBJECT_ID('dbo.v_avg_check_by_weekday', 'V') IS NOT NULL DROP VIEW dbo.v_avg_check_by_weekday;

IF OBJECT_ID('dbo.cancellation_log', 'U') IS NOT NULL DROP TABLE dbo.cancellation_log;
IF OBJECT_ID('dbo.dish_ingredients', 'U') IS NOT NULL DROP TABLE dbo.dish_ingredients;
IF OBJECT_ID('dbo.delivery_items', 'U') IS NOT NULL DROP TABLE dbo.delivery_items;
IF OBJECT_ID('dbo.deliveries', 'U') IS NOT NULL DROP TABLE dbo.deliveries;
IF OBJECT_ID('dbo.products', 'U') IS NOT NULL DROP TABLE dbo.products;
IF OBJECT_ID('dbo.suppliers', 'U') IS NOT NULL DROP TABLE dbo.suppliers;
IF OBJECT_ID('dbo.order_items', 'U') IS NOT NULL DROP TABLE dbo.order_items;
IF OBJECT_ID('dbo.orders', 'U') IS NOT NULL DROP TABLE dbo.orders;
IF OBJECT_ID('dbo.reservations', 'U') IS NOT NULL DROP TABLE dbo.reservations;
IF OBJECT_ID('dbo.shifts', 'U') IS NOT NULL DROP TABLE dbo.shifts;
IF OBJECT_ID('dbo.dishes', 'U') IS NOT NULL DROP TABLE dbo.dishes;
IF OBJECT_ID('dbo.categories', 'U') IS NOT NULL DROP TABLE dbo.categories;
IF OBJECT_ID('dbo.clients', 'U') IS NOT NULL DROP TABLE dbo.clients;
IF OBJECT_ID('dbo.waiters', 'U') IS NOT NULL DROP TABLE dbo.waiters;
IF OBJECT_ID('dbo.tables', 'U') IS NOT NULL DROP TABLE dbo.tables;
GO

/* ============================================================
   1. ТАБЛИЦЫ (15 шт.)
   ============================================================ */

CREATE TABLE dbo.categories (
    category_id   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    name          NVARCHAR(100) NOT NULL,
    description   NVARCHAR(500) NULL,
    CONSTRAINT UQ_categories_name UNIQUE (name)
);

CREATE TABLE dbo.dishes (
    dish_id       INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    category_id   INT NOT NULL,
    name          NVARCHAR(150) NOT NULL,
    description   NVARCHAR(500) NULL,
    price         DECIMAL(10,2) NOT NULL,
    cost_price    DECIMAL(10,2) NOT NULL CONSTRAINT DF_dishes_cost DEFAULT (0),
    is_available  BIT NOT NULL CONSTRAINT DF_dishes_avail DEFAULT (1),
    created_at    DATETIME2(0) NOT NULL CONSTRAINT DF_dishes_created DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_dishes_category FOREIGN KEY (category_id) REFERENCES dbo.categories(category_id),
    CONSTRAINT CK_dishes_price CHECK (price >= 0),
    CONSTRAINT CK_dishes_cost CHECK (cost_price >= 0)
);
CREATE INDEX IX_dishes_category ON dbo.dishes(category_id);

CREATE TABLE dbo.clients (
    client_id     INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    full_name     NVARCHAR(150) NULL,
    phone         NVARCHAR(20) NULL,
    email         NVARCHAR(100) NULL,
    created_at    DATETIME2(0) NOT NULL CONSTRAINT DF_clients_created DEFAULT (SYSUTCDATETIME())
);
CREATE INDEX IX_clients_phone ON dbo.clients(phone);

CREATE TABLE dbo.waiters (
    waiter_id     INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    full_name     NVARCHAR(150) NOT NULL,
    phone         NVARCHAR(20) NULL,
    hire_date     DATE NOT NULL CONSTRAINT DF_waiters_hire DEFAULT (CAST(GETDATE() AS DATE)),
    is_active     BIT NOT NULL CONSTRAINT DF_waiters_active DEFAULT (1)
);

CREATE TABLE dbo.tables (
    table_id      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    number        INT NOT NULL,
    capacity      INT NOT NULL,
    location      NVARCHAR(50) NULL,
    is_active     BIT NOT NULL CONSTRAINT DF_tables_active DEFAULT (1),
    CONSTRAINT UQ_tables_number UNIQUE (number),
    CONSTRAINT CK_tables_capacity CHECK (capacity > 0)
);

CREATE TABLE dbo.shifts (
    shift_id      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    waiter_id     INT NOT NULL,
    shift_date    DATE NOT NULL,
    start_time    TIME(0) NOT NULL,
    end_time      TIME(0) NOT NULL,
    CONSTRAINT FK_shifts_waiter FOREIGN KEY (waiter_id) REFERENCES dbo.waiters(waiter_id)
);
CREATE INDEX IX_shifts_waiter_date ON dbo.shifts(waiter_id, shift_date);

CREATE TABLE dbo.reservations (
    reservation_id INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    table_id       INT NOT NULL,
    client_id      INT NULL,
    reserved_at    DATETIME2(0) NOT NULL,
    guests_count   INT NOT NULL,
    status         NVARCHAR(20) NOT NULL CONSTRAINT DF_res_status DEFAULT (N'confirmed'),
    notes          NVARCHAR(500) NULL,
    created_at     DATETIME2(0) NOT NULL CONSTRAINT DF_res_created DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_res_table FOREIGN KEY (table_id) REFERENCES dbo.tables(table_id),
    CONSTRAINT FK_res_client FOREIGN KEY (client_id) REFERENCES dbo.clients(client_id),
    CONSTRAINT CK_res_guests CHECK (guests_count > 0),
    CONSTRAINT CK_res_status CHECK (status IN (N'confirmed', N'cancelled', N'completed', N'no_show'))
);
CREATE INDEX IX_reservations_table_time ON dbo.reservations(table_id, reserved_at);

CREATE TABLE dbo.orders (
    order_id      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    table_id      INT NOT NULL,
    waiter_id     INT NOT NULL,
    client_id     INT NULL,
    created_at    DATETIME2(0) NOT NULL CONSTRAINT DF_orders_created DEFAULT (SYSUTCDATETIME()),
    status        NVARCHAR(20) NOT NULL CONSTRAINT DF_orders_status DEFAULT (N'open'),
    total_amount  DECIMAL(12,2) NOT NULL CONSTRAINT DF_orders_total DEFAULT (0),
    tips          DECIMAL(10,2) NOT NULL CONSTRAINT DF_orders_tips DEFAULT (0),
    CONSTRAINT FK_orders_table FOREIGN KEY (table_id) REFERENCES dbo.tables(table_id),
    CONSTRAINT FK_orders_waiter FOREIGN KEY (waiter_id) REFERENCES dbo.waiters(waiter_id),
    CONSTRAINT FK_orders_client FOREIGN KEY (client_id) REFERENCES dbo.clients(client_id),
    CONSTRAINT CK_orders_status CHECK (status IN (N'open', N'closed', N'cancelled'))
);
CREATE INDEX IX_orders_created_at ON dbo.orders(created_at);
CREATE INDEX IX_orders_waiter ON dbo.orders(waiter_id);

CREATE TABLE dbo.order_items (
    order_item_id      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    order_id           INT NOT NULL,
    dish_id            INT NOT NULL,
    quantity           INT NOT NULL,
    price_at_order     DECIMAL(10,2) NOT NULL,
    status             NVARCHAR(20) NOT NULL CONSTRAINT DF_oi_status DEFAULT (N'new'),
    sent_to_kitchen_at DATETIME2(0) NULL,
    cancelled_at       DATETIME2(0) NULL,
    CONSTRAINT FK_oi_order FOREIGN KEY (order_id) REFERENCES dbo.orders(order_id) ON DELETE CASCADE,
    CONSTRAINT FK_oi_dish FOREIGN KEY (dish_id) REFERENCES dbo.dishes(dish_id),
    CONSTRAINT CK_oi_qty CHECK (quantity > 0),
    CONSTRAINT CK_oi_price CHECK (price_at_order >= 0),
    CONSTRAINT CK_oi_status CHECK (status IN (N'new', N'sent_to_kitchen', N'cooking', N'ready', N'served', N'cancelled'))
);
CREATE INDEX IX_order_items_order ON dbo.order_items(order_id);
CREATE INDEX IX_order_items_status ON dbo.order_items(status);

CREATE TABLE dbo.cancellation_log (
    log_id           INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    order_item_id    INT NOT NULL,
    cancelled_by     INT NULL,
    cancelled_at     DATETIME2(0) NOT NULL CONSTRAINT DF_clog_at DEFAULT (SYSUTCDATETIME()),
    reason           NVARCHAR(500) NULL,
    previous_status  NVARCHAR(20) NOT NULL,
    CONSTRAINT FK_clog_item FOREIGN KEY (order_item_id) REFERENCES dbo.order_items(order_item_id),
    CONSTRAINT FK_clog_waiter FOREIGN KEY (cancelled_by) REFERENCES dbo.waiters(waiter_id)
);
CREATE INDEX IX_cancellation_log_item ON dbo.cancellation_log(order_item_id);

CREATE TABLE dbo.suppliers (
    supplier_id    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    name           NVARCHAR(150) NOT NULL,
    phone          NVARCHAR(20) NULL,
    email          NVARCHAR(100) NULL,
    contact_person NVARCHAR(100) NULL
);

CREATE TABLE dbo.products (
    product_id         INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    name               NVARCHAR(150) NOT NULL,
    unit               NVARCHAR(20) NOT NULL CONSTRAINT DF_prod_unit DEFAULT (N'кг'),
    quantity_in_stock  DECIMAL(12,3) NOT NULL CONSTRAINT DF_prod_qty DEFAULT (0),
    min_quantity       DECIMAL(12,3) NOT NULL CONSTRAINT DF_prod_min DEFAULT (0),
    CONSTRAINT CK_prod_qty CHECK (quantity_in_stock >= 0)
);

CREATE TABLE dbo.deliveries (
    delivery_id    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    supplier_id    INT NOT NULL,
    delivery_date  DATE NOT NULL CONSTRAINT DF_del_date DEFAULT (CAST(GETDATE() AS DATE)),
    total_amount   DECIMAL(12,2) NULL,
    notes          NVARCHAR(500) NULL,
    CONSTRAINT FK_del_supplier FOREIGN KEY (supplier_id) REFERENCES dbo.suppliers(supplier_id)
);

CREATE TABLE dbo.delivery_items (
    delivery_item_id INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    delivery_id      INT NOT NULL,
    product_id       INT NOT NULL,
    quantity         DECIMAL(12,3) NOT NULL,
    price            DECIMAL(10,2) NOT NULL,
    CONSTRAINT FK_di_delivery FOREIGN KEY (delivery_id) REFERENCES dbo.deliveries(delivery_id) ON DELETE CASCADE,
    CONSTRAINT FK_di_product FOREIGN KEY (product_id) REFERENCES dbo.products(product_id),
    CONSTRAINT CK_di_qty CHECK (quantity > 0),
    CONSTRAINT CK_di_price CHECK (price >= 0)
);

CREATE TABLE dbo.dish_ingredients (
    dish_id          INT NOT NULL,
    product_id       INT NOT NULL,
    quantity_needed  DECIMAL(12,3) NOT NULL,
    CONSTRAINT PK_dish_ingredients PRIMARY KEY (dish_id, product_id),
    CONSTRAINT FK_diing_dish FOREIGN KEY (dish_id) REFERENCES dbo.dishes(dish_id) ON DELETE CASCADE,
    CONSTRAINT FK_diing_product FOREIGN KEY (product_id) REFERENCES dbo.products(product_id),
    CONSTRAINT CK_diing_qty CHECK (quantity_needed > 0)
);
GO

PRINT N'OK: 15 tables created.';
GO

/* ============================================================
   2. БИЗНЕС-ЛОГИКА
   ============================================================ */

CREATE TRIGGER dbo.trg_order_item_cancellation
ON dbo.order_items
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.cancellation_log (order_item_id, cancelled_by, cancelled_at, reason, previous_status)
    SELECT
        i.order_item_id,
        NULL,
        SYSUTCDATETIME(),
        N'Отмена после отправки на кухню',
        d.status
    FROM inserted i
    INNER JOIN deleted d ON d.order_item_id = i.order_item_id
    WHERE i.status = N'cancelled'
      AND ISNULL(d.status, N'') <> N'cancelled'
      AND d.sent_to_kitchen_at IS NOT NULL;

    UPDATE oi
       SET cancelled_at = SYSUTCDATETIME()
      FROM dbo.order_items oi
      INNER JOIN inserted i ON i.order_item_id = oi.order_item_id
      INNER JOIN deleted d ON d.order_item_id = i.order_item_id
     WHERE i.status = N'cancelled'
       AND ISNULL(d.status, N'') <> N'cancelled'
       AND oi.cancelled_at IS NULL;
END;
GO

CREATE PROCEDURE dbo.cancel_order_item
    @order_item_id INT,
    @cancelled_by  INT,
    @reason        NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @old_status NVARCHAR(20);
    DECLARE @sent_at DATETIME2(0);

    SELECT @old_status = status, @sent_at = sent_to_kitchen_at
      FROM dbo.order_items WITH (UPDLOCK, ROWLOCK)
     WHERE order_item_id = @order_item_id;

    IF @old_status IS NULL
    BEGIN
        RAISERROR(N'Позиция заказа %d не найдена', 16, 1, @order_item_id);
        RETURN;
    END;

    IF @old_status = N'cancelled'
    BEGIN
        RAISERROR(N'Позиция уже отменена', 16, 1);
        RETURN;
    END;

    BEGIN TRANSACTION;

    UPDATE dbo.order_items
       SET status = N'cancelled',
           cancelled_at = SYSUTCDATETIME()
     WHERE order_item_id = @order_item_id;

    IF @sent_at IS NOT NULL
    BEGIN
        UPDATE dbo.cancellation_log
           SET cancelled_by = @cancelled_by,
               reason = COALESCE(@reason, reason)
         WHERE log_id = (
             SELECT TOP (1) log_id
               FROM dbo.cancellation_log
              WHERE order_item_id = @order_item_id
              ORDER BY cancelled_at DESC
         );
    END;

    COMMIT TRANSACTION;
END;
GO

CREATE PROCEDURE dbo.recalc_order_total
    @order_id INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.orders
       SET total_amount = COALESCE((
            SELECT SUM(quantity * price_at_order)
              FROM dbo.order_items
             WHERE order_id = @order_id
               AND status <> N'cancelled'
       ), 0)
     WHERE order_id = @order_id;
END;
GO

CREATE TRIGGER dbo.trg_order_items_recalc
ON dbo.order_items
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH affected AS (
        SELECT order_id FROM inserted
        UNION
        SELECT order_id FROM deleted
    )
    UPDATE o
       SET total_amount = COALESCE((
            SELECT SUM(oi.quantity * oi.price_at_order)
              FROM dbo.order_items oi
             WHERE oi.order_id = o.order_id
               AND oi.status <> N'cancelled'
       ), 0)
      FROM dbo.orders o
      INNER JOIN affected a ON a.order_id = o.order_id;
END;
GO

CREATE VIEW dbo.menu_for_waiter
AS
SELECT
    d.dish_id,
    d.name AS dish_name,
    d.description,
    d.price,
    c.category_id,
    c.name AS category_name,
    d.is_available
FROM dbo.dishes d
INNER JOIN dbo.categories c ON c.category_id = d.category_id
WHERE d.is_available = 1;
GO

CREATE VIEW dbo.menu_for_manager
AS
SELECT
    d.dish_id,
    d.name AS dish_name,
    d.description,
    d.price,
    d.cost_price,
    CAST(d.price - d.cost_price AS DECIMAL(10,2)) AS margin,
    CAST(CASE WHEN d.price > 0
              THEN (d.price - d.cost_price) / d.price * 100.0
              ELSE 0 END AS DECIMAL(5,1)) AS margin_pct,
    c.name AS category_name,
    d.is_available
FROM dbo.dishes d
INNER JOIN dbo.categories c ON c.category_id = d.category_id;
GO

CREATE VIEW dbo.v_avg_check_by_waiter
AS
SELECT
    w.waiter_id,
    w.full_name AS waiter_name,
    COUNT(DISTINCT o.order_id) AS orders_count,
    CAST(AVG(o.total_amount) AS DECIMAL(12,2)) AS avg_check,
    CAST(SUM(o.total_amount) AS DECIMAL(12,2)) AS total_revenue
FROM dbo.orders o
INNER JOIN dbo.waiters w ON w.waiter_id = o.waiter_id
WHERE o.status = N'closed'
  AND o.total_amount > 0
GROUP BY w.waiter_id, w.full_name;
GO

CREATE VIEW dbo.v_avg_check_by_weekday
AS
SELECT
    DATEPART(WEEKDAY, o.created_at) AS weekday_num,
    DATENAME(WEEKDAY, o.created_at) AS weekday_name,
    COUNT(DISTINCT o.order_id) AS orders_count,
    CAST(AVG(o.total_amount) AS DECIMAL(12,2)) AS avg_check,
    CAST(SUM(o.total_amount) AS DECIMAL(12,2)) AS total_revenue
FROM dbo.orders o
WHERE o.status = N'closed'
  AND o.total_amount > 0
GROUP BY DATEPART(WEEKDAY, o.created_at), DATENAME(WEEKDAY, o.created_at);
GO

PRINT N'OK: Business logic created.';
GO

/* ============================================================
   3. ПРОДАКШН: Indexed View + индексы
   ============================================================ */

CREATE VIEW dbo.vw_menu_indexed
WITH SCHEMABINDING
AS
SELECT
    d.dish_id,
    d.name AS dish_name,
    d.description,
    d.price,
    c.category_id,
    c.name AS category_name,
    d.is_available
FROM dbo.dishes d
INNER JOIN dbo.categories c ON c.category_id = d.category_id
WHERE d.is_available = 1;
GO

CREATE UNIQUE CLUSTERED INDEX IX_vw_menu_indexed
    ON dbo.vw_menu_indexed (dish_id);
GO

CREATE NONCLUSTERED INDEX IX_vw_menu_category
    ON dbo.vw_menu_indexed (category_name, dish_name);
GO

CREATE NONCLUSTERED INDEX IX_dishes_category_available
    ON dbo.dishes (category_id)
    WHERE is_available = 1;

CREATE NONCLUSTERED INDEX IX_orders_waiter_created
    ON dbo.orders (waiter_id, created_at);

CREATE NONCLUSTERED INDEX IX_orders_status_created
    ON dbo.orders (status, created_at)
    WHERE status = N'closed';
GO

PRINT N'OK: Indexed View and indexes created.';
GO

/* ============================================================
   4. ТЕСТОВЫЕ ДАННЫЕ
   ============================================================ */

INSERT INTO dbo.categories (name, description) VALUES
(N'Салаты', N'Холодные закуски'),
(N'Супы', N'Первые блюда'),
(N'Горячее', N'Основные блюда'),
(N'Десерты', N'Сладкое'),
(N'Напитки', N'Напитки');

INSERT INTO dbo.dishes (category_id, name, description, price, cost_price) VALUES
(1, N'Цезарь с курицей', N'С соусом цезарь', 450.00, 180.00),
(1, N'Греческий', N'Фета, оливки', 390.00, 140.00),
(2, N'Борщ', N'Со сметаной', 320.00, 95.00),
(2, N'Крем-суп грибной', N'Из белых грибов', 350.00, 110.00),
(3, N'Стейк рибай', N'300 г', 1200.00, 550.00),
(3, N'Паста карбонара', N'Бекон, пармезан', 480.00, 160.00),
(3, N'Котлета по-киевски', N'С пюре', 520.00, 190.00),
(4, N'Тирамису', N'Классика', 380.00, 120.00),
(4, N'Чизкейк', N'Нью-Йорк', 360.00, 110.00),
(5, N'Капучино', N'250 мл', 220.00, 45.00),
(5, N'Лимонад', N'0.5 л', 250.00, 60.00);

INSERT INTO dbo.waiters (full_name, phone, hire_date) VALUES
(N'Иванов Иван Иванович', N'+79001112233', '2023-05-15'),
(N'Сидорова Анна Петровна', N'+79002223344', '2024-01-10'),
(N'Козлов Дмитрий Сергеевич', N'+79003334455', '2022-11-01');

INSERT INTO dbo.tables (number, capacity, location) VALUES
(1, 2, N'у окна'),
(2, 2, N'у окна'),
(3, 4, N'центр'),
(4, 4, N'центр'),
(5, 6, N'VIP'),
(6, 4, N'терраса');

INSERT INTO dbo.clients (full_name, phone, email) VALUES
(N'Петров Алексей', N'+79005556677', N'petrov@mail.ru'),
(N'Смирнова Ольга', N'+79006667788', N'smirnova@mail.ru'),
(N'Кузнецов Игорь', N'+79007778899', NULL);

INSERT INTO dbo.shifts (waiter_id, shift_date, start_time, end_time) VALUES
(1, CAST(GETDATE() AS DATE), '10:00', '18:00'),
(2, CAST(GETDATE() AS DATE), '12:00', '22:00'),
(3, CAST(GETDATE() AS DATE), '18:00', '23:59');

INSERT INTO dbo.reservations (table_id, client_id, reserved_at, guests_count, status, notes) VALUES
(5, 1, DATEADD(HOUR, 19, DATEADD(DAY, 1, CAST(CAST(GETDATE() AS DATE) AS DATETIME2(0)))), 4, N'confirmed', N'День рождения'),
(3, 2, DATEADD(HOUR, 20, DATEADD(DAY, 2, CAST(CAST(GETDATE() AS DATE) AS DATETIME2(0)))), 3, N'confirmed', NULL);

INSERT INTO dbo.orders (table_id, waiter_id, client_id, created_at, status, tips) VALUES
(3, 1, 1, DATEADD(HOUR, -2, SYSUTCDATETIME()), N'closed', 200),
(1, 2, 2, DATEADD(HOUR, -1, SYSUTCDATETIME()), N'closed', 100),
(4, 1, NULL, DATEADD(MINUTE, -30, SYSUTCDATETIME()), N'open', 0),
(5, 3, 3, DATEADD(DAY, -3, SYSUTCDATETIME()), N'closed', 150);

INSERT INTO dbo.order_items (order_id, dish_id, quantity, price_at_order, status, sent_to_kitchen_at) VALUES
(1, 1, 2, 450.00, N'served', DATEADD(MINUTE, -110, SYSUTCDATETIME())),
(1, 3, 1, 320.00, N'served', DATEADD(MINUTE, -110, SYSUTCDATETIME())),
(1, 5, 1, 1200.00, N'served', DATEADD(MINUTE, -100, SYSUTCDATETIME())),
(1, 10, 2, 220.00, N'served', DATEADD(MINUTE, -90, SYSUTCDATETIME())),
(2, 2, 1, 390.00, N'served', DATEADD(MINUTE, -50, SYSUTCDATETIME())),
(2, 6, 2, 480.00, N'served', DATEADD(MINUTE, -45, SYSUTCDATETIME())),
(2, 8, 1, 380.00, N'served', DATEADD(MINUTE, -30, SYSUTCDATETIME())),
(3, 4, 1, 350.00, N'sent_to_kitchen', DATEADD(MINUTE, -20, SYSUTCDATETIME())),
(3, 7, 1, 520.00, N'new', NULL),
(4, 5, 2, 1200.00, N'served', DATEADD(HOUR, -68, SYSUTCDATETIME())),
(4, 9, 2, 360.00, N'served', DATEADD(HOUR, -67, SYSUTCDATETIME()));

EXEC dbo.recalc_order_total @order_id = 1;
EXEC dbo.recalc_order_total @order_id = 2;
EXEC dbo.recalc_order_total @order_id = 3;
EXEC dbo.recalc_order_total @order_id = 4;

INSERT INTO dbo.suppliers (name, phone, contact_person) VALUES
(N'ООО ФрешПродукт', N'+74951234567', N'Сергей'),
(N'ИП Молочный край', N'+74957654321', N'Анна');

INSERT INTO dbo.products (name, unit, quantity_in_stock, min_quantity) VALUES
(N'Куриное филе', N'кг', 25.5, 5),
(N'Сыр пармезан', N'кг', 8.0, 2),
(N'Говядина рибай', N'кг', 12.0, 3),
(N'Картофель', N'кг', 50.0, 10),
(N'Кофе зерновой', N'кг', 15.0, 3);

INSERT INTO dbo.dish_ingredients (dish_id, product_id, quantity_needed) VALUES
(1, 1, 0.150),
(1, 2, 0.030),
(5, 3, 0.300);

INSERT INTO dbo.deliveries (supplier_id, delivery_date, total_amount) VALUES
(1, DATEADD(DAY, -2, CAST(GETDATE() AS DATE)), 45000.00),
(2, DATEADD(DAY, -1, CAST(GETDATE() AS DATE)), 12000.00);

INSERT INTO dbo.delivery_items (delivery_id, product_id, quantity, price) VALUES
(1, 1, 20, 320.00),
(1, 3, 10, 890.00),
(2, 2, 5, 1100.00);
GO

PRINT N'=== База restaurant_db готова ===';
PRINT N'Таблиц: 15';
PRINT N'Представления: menu_for_waiter, menu_for_manager, v_avg_check_*, vw_menu_indexed';
PRINT N'Триггеры: аудит отмен, пересчёт суммы заказа';
PRINT N'Процедуры: cancel_order_item, recalc_order_total';
GO

-- Проверка загрузки данных
SELECT N'Меню (для официанта)' AS [Объект], COUNT(*) AS [Кол-во строк] FROM dbo.menu_for_waiter
UNION ALL SELECT N'Заказы', COUNT(*) FROM dbo.orders
UNION ALL SELECT N'Позиции заказов', COUNT(*) FROM dbo.order_items
UNION ALL SELECT N'Средний чек по официантам', COUNT(*) FROM dbo.v_avg_check_by_waiter;
GO

-- Демо для защиты
SELECT
    dish_name      AS [Блюдо],
    category_name  AS [Категория],
    price          AS [Цена]
FROM dbo.menu_for_waiter
ORDER BY category_name, dish_name;
GO

SELECT
    waiter_name    AS [Официант],
    orders_count   AS [Заказов],
    avg_check      AS [Средний чек],
    total_revenue  AS [Выручка]
FROM dbo.v_avg_check_by_waiter
ORDER BY avg_check DESC;
GO


-- Setup
DROP TABLE IF EXISTS accounts;
DROP TABLE IF EXISTS products;

CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    balance DECIMAL(10, 2) DEFAULT 0.00
);
CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    shop VARCHAR(100) NOT NULL,
    product VARCHAR(100) NOT NULL,
    price DECIMAL(10, 2) NOT NULL
);
INSERT INTO accounts (name, balance) VALUES ('Alice', 1000.00), ('Bob', 500.00), ('Wally', 750.00);
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Coke', 2.50), ('Joe''s Shop', 'Pepsi', 3.00);

-- Task 1
BEGIN;
UPDATE accounts SET balance = balance - 100.00 WHERE name = 'Alice';
UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Bob';
COMMIT;
SELECT * FROM accounts;
-- a) Alice = 900.00, Bob = 600.00.
-- b) Atomicity: either both UPDATEs are applied or neither. Money is never lost or created from nothing.
-- c) Without a transaction, 100 would be deducted from Alice but Bob would not receive it: the money is lost and the database is inconsistent.

-- Task 2
BEGIN;
UPDATE accounts SET balance = balance - 500.00 WHERE name = 'Alice';
SELECT * FROM accounts WHERE name = 'Alice';
ROLLBACK;
SELECT * FROM accounts WHERE name = 'Alice';
-- a) 400.00 (900 - 500).
-- b) 900.00, the change was undone.
-- c) On an error in the middle of an operation, a constraint violation, insufficient funds, or invalid user input.

-- Task 3
BEGIN;
UPDATE accounts SET balance = balance - 100.00 WHERE name = 'Alice';
SAVEPOINT my_savepoint;
UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Bob';
ROLLBACK TO my_savepoint;
UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Wally';
COMMIT;
SELECT * FROM accounts;
-- a) Alice = 800.00, Bob = 600.00, Wally = 850.00.
-- b) Bob was credited inside the transaction, but ROLLBACK TO my_savepoint undid it, so his balance is unchanged in the final state.
-- c) You can undo only part of the work and keep the rest, without starting over.

-- Task 4 (Scenario A, Terminal 1)
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop';
SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- Task 4 (Scenario A, Terminal 2)
BEGIN;
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Fanta', 3.50);
COMMIT;

-- Task 4 (Scenario B, Terminal 1)
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT * FROM products WHERE shop = 'Joe''s Shop';
SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;
-- a) Scenario A: before T2 commits, Terminal 1 sees Coke 2.50 and Pepsi 3.00; after the commit it sees only Fanta 3.50.
-- b) Scenario B: Terminal 1 sees Coke and Pepsi both times, because the snapshot is fixed for the whole transaction.
-- c) READ COMMITTED sees the latest committed data on every query (non-repeatable reads and phantoms are possible).
--    SERIALIZABLE keeps data stable for the whole transaction, as if transactions ran one after another.

-- Task 5 (Terminal 1)
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price), MIN(price) FROM products WHERE shop = 'Joe''s Shop';
SELECT MAX(price), MIN(price) FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- Task 5 (Terminal 2)
BEGIN;
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Sprite', 4.00);
COMMIT;
-- a) No, Sprite is not visible: in PostgreSQL REPEATABLE READ uses a snapshot and does not allow phantom reads.
-- b) Phantom read: re-running a query with the same condition within one transaction returns a different set of rows,
--    because another transaction inserted or deleted rows and committed.
-- c) SERIALIZABLE (per the SQL standard); in PostgreSQL, REPEATABLE READ as well.

-- Task 6 (Terminal 1)
BEGIN TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop';
SELECT * FROM products WHERE shop = 'Joe''s Shop';
SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- Task 6 (Terminal 2)
BEGIN;
UPDATE products SET price = 99.99 WHERE product = 'Fanta';
ROLLBACK;
-- a) No, 99.99 is not visible: PostgreSQL treats READ UNCOMMITTED as READ COMMITTED.
--    In a DBMS with real dirty reads it would be visible, which is a problem because that value is later rolled back.
-- b) Dirty read: reading data changed by another transaction that has not been committed yet.
-- c) The data may be rolled back and turn out to be false; consistency and isolation are violated.

-- Exercise 1
BEGIN;
DO $$
BEGIN
    IF (SELECT balance FROM accounts WHERE name = 'Bob') < 200 THEN
        RAISE EXCEPTION 'Insufficient funds';
    END IF;
    UPDATE accounts SET balance = balance - 200 WHERE name = 'Bob';
    UPDATE accounts SET balance = balance + 200 WHERE name = 'Wally';
END $$;
COMMIT;
SELECT * FROM accounts;

-- Exercise 2
BEGIN;
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Lemonade', 1.00);
SAVEPOINT sp1;
UPDATE products SET price = 2.00 WHERE product = 'Lemonade';
SAVEPOINT sp2;
DELETE FROM products WHERE product = 'Lemonade';
ROLLBACK TO sp1;
COMMIT;
SELECT * FROM products;
-- Final state: Lemonade is in the table with price 1.00.

-- Exercise 3 (Terminal 1 and Terminal 2, same code)
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
UPDATE accounts SET balance = balance - 500 WHERE name = 'Alice' AND balance >= 500;
COMMIT;
-- READ COMMITTED: T2 waits for T1 to commit, then rechecks the condition, gets UPDATE 0, no overdraft.
-- REPEATABLE READ / SERIALIZABLE: T2 gets a "could not serialize access" error and must ROLLBACK and retry.

-- Exercise 4 (without transactions)
SELECT MAX(price) FROM products WHERE shop = 'Joe''s Shop';
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Fanta', 3.50);
SELECT MIN(price) FROM products WHERE shop = 'Joe''s Shop';
-- MAX is less than MIN because the queries saw data from before and after the change.

-- Exercise 4 (with a transaction)
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price), MIN(price) FROM products WHERE shop = 'Joe''s Shop';
COMMIT;
-- Both values come from the same snapshot, so there is no contradiction.
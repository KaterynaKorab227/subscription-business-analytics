
-- ============================================
-- ЗАВДАННЯ 1. Побудова воронки шляху користувача до підписки
-- ============================================

-- 1.1. Визначаємо загальну кількість зареєстрованих користувачів за країнами

SELECT country, COUNT(user_id) AS signup_users
FROM users
GROUP BY country
ORDER BY signup_users DESC;


-- 1.2. Визначаємо кількість користувачів, які розпочали Trial

SELECT u.country, COUNT(DISTINCT t.user_id) AS trial_users
FROM transactions t JOIN users u ON t.user_id = u.user_id
WHERE t.transaction_type = 'trial_start'
GROUP BY u.country
ORDER BY trial_users DESC;


-- 1.3. Визначаємо кількість користувачів, які здійснили першу оплату (First Payment)

SELECT u.country, COUNT(DISTINCT t.user_id) AS first_payment_users
FROM transactions t JOIN users u ON t.user_id = u.user_id
WHERE t.transaction_type = 'first_payment'
GROUP BY u.country
ORDER BY first_payment_users DESC;


-- 1.4. Визначаємо кількість користувачів, які хоча б один раз продовжили підписку

SELECT u.country, COUNT(DISTINCT t.user_id) AS renewal_users
FROM transactions t JOIN users u ON t.user_id = u.user_id
WHERE t.transaction_type = 'renewal'
GROUP BY u.country
ORDER BY renewal_users DESC;


-- 1.5. Визначаємо кількість користувачів, які оновили підписку

SELECT u.country, COUNT(DISTINCT t.user_id) AS upgrade_users
FROM transactions t JOIN users u ON t.user_id = u.user_id
WHERE t.transaction_type = 'upgrade'
GROUP BY u.country
ORDER BY upgrade_users DESC;


-- 1.6. Формуємо зведену таблицю етапів воронки за країнами методом умовної агрегації

SELECT u.country,
       COUNT(DISTINCT u.user_id) AS signup_users,
       COUNT(DISTINCT CASE WHEN t.transaction_type = 'trial_start' THEN t.user_id END) AS trial_users,
       COUNT(DISTINCT CASE WHEN t.transaction_type = 'first_payment' THEN t.user_id END) AS first_payment_users,
       COUNT(DISTINCT CASE WHEN t.transaction_type = 'renewal' THEN t.user_id END) AS renewal_users,
       COUNT(DISTINCT CASE WHEN t.transaction_type = 'upgrade' THEN t.user_id END) AS upgrade_users
FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
GROUP BY u.country;


-- 1.7. Визначаємо наявність Trial та First Payment для кожного зареєстрованого користувача

WITH user_flags AS (
    SELECT u.user_id,
           u.country,
           MAX(CASE WHEN t.transaction_type = 'trial_start' THEN 1 ELSE 0 END) AS has_trial,
           MAX(CASE WHEN t.transaction_type = 'first_payment' THEN 1 ELSE 0 END) AS has_paid
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.user_id, u.country)
SELECT country,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 1 THEN 1 ELSE 0 END) AS trial_paid_users,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 0 THEN 1 ELSE 0 END) AS trial_not_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 1 THEN 1 ELSE 0 END) AS direct_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 0 THEN 1 ELSE 0 END) AS no_trial_no_paid_users
FROM user_flags
GROUP BY country;


-- 1.8. Перевіряємо послідовність Trial та First Payment

WITH user_dates AS (
    SELECT u.user_id,
           u.country,
           MIN(CASE WHEN t.transaction_type = 'trial_start' THEN t.date END) AS trial_date,
           MIN(CASE WHEN t.transaction_type = 'first_payment' THEN t.date END) AS first_payment_date
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.user_id, u.country)
SELECT *
FROM user_dates
WHERE trial_date IS NOT NULL
    AND first_payment_date IS NOT NULL
    AND first_payment_date <= trial_date;


-- 1.9. Формуємо фінальний датасет воронки
-- шляхом об'єднання CTE за допомогою LEFT JOIN

-- Початковий варіант фінального датасету.
-- Збережено для демонстрації процесу оптимізації.
-- Для подальшого аналізу використовуємо запит 1.9.1.

WITH funnel AS (
    SELECT u.country,
           COUNT(DISTINCT u.user_id) AS signup_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'trial_start' THEN t.user_id END) AS trial_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'first_payment' THEN t.user_id END) AS first_payment_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'renewal' THEN t.user_id END) AS renewal_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'upgrade' THEN t.user_id END) AS upgrade_users
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.country),
user_segments AS (
    WITH user_flags AS (
        SELECT u.user_id,
               u.country,
               MAX(CASE WHEN t.transaction_type = 'trial_start' THEN 1 ELSE 0 END) AS has_trial,
               MAX(CASE WHEN t.transaction_type = 'first_payment' THEN 1 ELSE 0 END) AS has_paid
        FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
        GROUP BY u.user_id, u.country)
    SELECT country,
           SUM(CASE WHEN has_trial = 1 AND has_paid = 1 THEN 1 ELSE 0 END) AS trial_paid_users,
           SUM(CASE WHEN has_trial = 1 AND has_paid = 0 THEN 1 ELSE 0 END) AS trial_not_paid_users,
           SUM(CASE WHEN has_trial = 0 AND has_paid = 1 THEN 1 ELSE 0 END) AS direct_paid_users,
           SUM(CASE WHEN has_trial = 0 AND has_paid = 0 THEN 1 ELSE 0 END) AS no_trial_no_paid_users
    FROM user_flags
    GROUP BY country)
SELECT f.*,
       s.trial_paid_users,
       s.trial_not_paid_users,
       s.direct_paid_users,
       s.no_trial_no_paid_users
FROM funnel f
LEFT JOIN user_segments s ON f.country = s.country;


-- 1.9.1. Альтернативний фінальний запит.
-- Використовуємо єдиний CTE з ознаками поведінки користувачів
-- для усунення повторного JOIN та спрощення структури запиту.

WITH user_flags AS (
    SELECT u.user_id,
           u.country,
           MAX(CASE WHEN t.transaction_type = 'trial_start' THEN 1 ELSE 0 END) AS has_trial,
           MAX(CASE WHEN t.transaction_type = 'first_payment' THEN 1 ELSE 0 END) AS has_paid,
           MAX(CASE WHEN t.transaction_type = 'renewal' THEN 1 ELSE 0 END) AS has_renewal,
           MAX(CASE WHEN t.transaction_type = 'upgrade' THEN 1 ELSE 0 END) AS has_upgrade
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.user_id, u.country)
SELECT country,
       COUNT(user_id) AS signup_users,
       SUM(has_trial) AS trial_users,
       SUM(has_paid) AS first_payment_users,
       SUM(has_renewal) AS renewal_users,
       SUM(has_upgrade) AS upgrade_users,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 1 THEN 1 ELSE 0 END) AS trial_paid_users,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 0 THEN 1 ELSE 0 END) AS trial_not_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 1 THEN 1 ELSE 0 END) AS direct_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 0 THEN 1 ELSE 0 END) AS no_trial_no_paid_users
FROM user_flags
GROUP BY country;


-- 1.10. Перевіряємо послідовність Renewal та Upgrade

WITH user_dates AS (
    SELECT u.user_id,
           u.country,
           MIN(CASE WHEN t.transaction_type = 'renewal' THEN t.date END) AS renewal_date,
           MIN(CASE WHEN t.transaction_type = 'upgrade' THEN t.date END) AS upgrade_date
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.user_id, u.country)
SELECT *
FROM user_dates
WHERE upgrade_date IS NOT NULL
    AND (renewal_date IS NULL OR upgrade_date <= renewal_date);


-- 1.11. Порівняння продуктивності двох фінальних SQL-запитів через EXPLAIN ANALYZE

-- Початковий варіант

EXPLAIN ANALYZE
WITH funnel AS (
    SELECT u.country,
           COUNT(DISTINCT u.user_id) AS signup_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'trial_start' THEN t.user_id END) AS trial_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'first_payment' THEN t.user_id END) AS first_payment_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'renewal' THEN t.user_id END) AS renewal_users,
           COUNT(DISTINCT CASE WHEN t.transaction_type = 'upgrade' THEN t.user_id END) AS upgrade_users
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.country),
user_segments AS (
    WITH user_flags AS (
        SELECT u.user_id,
               u.country,
               MAX(CASE WHEN t.transaction_type = 'trial_start' THEN 1 ELSE 0 END) AS has_trial,
               MAX(CASE WHEN t.transaction_type = 'first_payment' THEN 1 ELSE 0 END) AS has_paid
        FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
        GROUP BY u.user_id, u.country)
    SELECT country,
           SUM(CASE WHEN has_trial = 1 AND has_paid = 1 THEN 1 ELSE 0 END) AS trial_paid_users,
           SUM(CASE WHEN has_trial = 1 AND has_paid = 0 THEN 1 ELSE 0 END) AS trial_not_paid_users,
           SUM(CASE WHEN has_trial = 0 AND has_paid = 1 THEN 1 ELSE 0 END) AS direct_paid_users,
           SUM(CASE WHEN has_trial = 0 AND has_paid = 0 THEN 1 ELSE 0 END) AS no_trial_no_paid_users
    FROM user_flags
    GROUP BY country)
SELECT f.*,
       s.trial_paid_users,
       s.trial_not_paid_users,
       s.direct_paid_users,
       s.no_trial_no_paid_users
FROM funnel f
LEFT JOIN user_segments s ON f.country = s.country;


-- Оптимізований варіант

EXPLAIN ANALYZE
WITH user_flags AS (
    SELECT u.user_id,
           u.country,
           MAX(CASE WHEN t.transaction_type = 'trial_start' THEN 1 ELSE 0 END) AS has_trial,
           MAX(CASE WHEN t.transaction_type = 'first_payment' THEN 1 ELSE 0 END) AS has_paid,
           MAX(CASE WHEN t.transaction_type = 'renewal' THEN 1 ELSE 0 END) AS has_renewal,
           MAX(CASE WHEN t.transaction_type = 'upgrade' THEN 1 ELSE 0 END) AS has_upgrade
    FROM users u LEFT JOIN transactions t ON t.user_id = u.user_id
    GROUP BY u.user_id, u.country)
SELECT country,
       COUNT(user_id) AS signup_users,
       SUM(has_trial) AS trial_users,
       SUM(has_paid) AS first_payment_users,
       SUM(has_renewal) AS renewal_users,
       SUM(has_upgrade) AS upgrade_users,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 1 THEN 1 ELSE 0 END) AS trial_paid_users,
       SUM(CASE WHEN has_trial = 1 AND has_paid = 0 THEN 1 ELSE 0 END) AS trial_not_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 1 THEN 1 ELSE 0 END) AS direct_paid_users,
       SUM(CASE WHEN has_trial = 0 AND has_paid = 0 THEN 1 ELSE 0 END) AS no_trial_no_paid_users
FROM user_flags
GROUP BY country;


-- РЕЗУЛЬТАТИ ПОРІВНЯННЯ ПРОДУКТИВНОСТІ

-- Початковий запит:
-- Час виконання: 320 мс
-- Кількість CTE: 3
-- Кількість JOIN: 3
--
-- Оптимізований запит:
-- Час виконання: 163 мс
-- Кількість CTE: 1
-- Кількість JOIN: 1
--
-- Скорочення часу виконання: 48,44%
-- Коефіцієнт прискорення: 1,96 раза
--
-- Оптимізація досягнута шляхом усунення повторного
-- об'єднання первинних таблиць, скорочення кількості CTE
-- та спрощення агрегації.
--
-- Результати отримані за одного вимірювання кожного
-- запиту через EXPLAIN ANALYZE.
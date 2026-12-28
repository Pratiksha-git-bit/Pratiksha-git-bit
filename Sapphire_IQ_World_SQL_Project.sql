/* =====================================================================
   PROJECT   : Global Population & Geographic Insights Using SQL
   COMPANY   : Sapphire IQ
   DATABASE  : MySQL World Database (tables: country, city, countrylanguage)

   HOW THE TABLES CONNECT
     city.CountryCode            = country.Code
     countrylanguage.CountryCode = country.Code
     country.Capital             = city.ID

   BEFORE YOU START: import world.sql first, then run this file
   one task at a time (cursor inside the query, then Ctrl + Enter).
   ===================================================================== */

USE world;

-- Quick check that the import worked. Expected: 239, 4079, 984
SELECT (SELECT COUNT(*) FROM country)         AS countries,
       (SELECT COUNT(*) FROM city)            AS cities,
       (SELECT COUNT(*) FROM countrylanguage) AS language_rows;


/* =====================================================================
   OBJECTIVE 1: EXPLORE COUNTRY AND CITY INFORMATION
   ===================================================================== */

-- Task 1.1: List of all countries. Expected: 239 rows
SELECT Code, Name, Continent, Region
FROM country
ORDER BY Name;

-- Task 1.2: First 10 countries along with their population
-- "First 10" is read as the first 10 alphabetically.
-- Without ORDER BY, MySQL does not guarantee which 10 rows you get.
SELECT Name, Population
FROM country
ORDER BY Name
LIMIT 10;

-- Task 1.2 (extra): the 10 MOST POPULATED countries, for the
-- business question "which countries have the highest population?"
SELECT Name, Population
FROM country
ORDER BY Population DESC
LIMIT 10;

-- Task 1.3: Countries in Asia, Europe and Africa. Expected: 155 rows
SELECT Name, Continent, Population
FROM country
WHERE Continent IN ('Asia', 'Europe', 'Africa')
ORDER BY Continent, Name;

-- Task 1.4: Cities with population above 5 million, largest first
SELECT Name AS City, CountryCode, Population
FROM city
WHERE Population > 5000000
ORDER BY Population DESC;


/* =====================================================================
   OBJECTIVE 2: CONNECT INFORMATION FROM MULTIPLE TABLES
   ===================================================================== */

-- Task 2.1: Each city with its country name. Expected: 4079 rows
SELECT ci.Name AS City, co.Name AS Country
FROM city AS ci
INNER JOIN country AS co ON ci.CountryCode = co.Code
ORDER BY co.Name, ci.Name;

-- Task 2.2: Each country with its capital city. Expected: 239 rows
-- country.Capital stores a city ID, so we join on city.ID.
-- LEFT JOIN keeps the 7 territories that have no capital.
SELECT co.Name AS Country,
       COALESCE(ci.Name, 'No capital recorded') AS Capital
FROM country AS co
LEFT JOIN city AS ci ON co.Capital = ci.ID
ORDER BY co.Name;

-- Task 2.3: Country name, city name and language spoken
-- Languages are stored per COUNTRY, not per city. So each city repeats
-- once for every language of its country (a "many-to-many" result).
-- Expected: 30670 rows
SELECT co.Name AS Country,
       ci.Name AS City,
       cl.Language
FROM country AS co
INNER JOIN city            AS ci ON ci.CountryCode = co.Code
INNER JOIN countrylanguage AS cl ON cl.CountryCode = co.Code
ORDER BY co.Name, ci.Name, cl.Language;

-- Task 2.4: Countries with no city in the city table. Expected: 7 rows
-- LEFT JOIN keeps every country; where no city matched, ci.ID is NULL.
SELECT co.Code, co.Name AS Country, co.Continent
FROM country AS co
LEFT JOIN city AS ci ON ci.CountryCode = co.Code
WHERE ci.ID IS NULL
ORDER BY co.Name;


/* =====================================================================
   OBJECTIVE 3: ANALYSE POPULATION AND PREPARE REPORTS
   ===================================================================== */

-- Task 3.1: Number of countries in each continent
SELECT Continent, COUNT(*) AS Total_Countries
FROM country
GROUP BY Continent
ORDER BY Total_Countries DESC;

-- Task 3.2: Total population of each continent
SELECT Continent, SUM(Population) AS Total_Population
FROM country
GROUP BY Continent
ORDER BY Total_Population DESC;

-- Task 3.3: Average country population for each continent
SELECT Continent, ROUND(AVG(Population), 0) AS Avg_Country_Population
FROM country
GROUP BY Continent
ORDER BY Avg_Country_Population DESC;

-- Task 3.4: Continents with total population above 500 million
-- WHERE filters rows before grouping; HAVING filters groups after SUM.
SELECT Continent, SUM(Population) AS Total_Population
FROM country
GROUP BY Continent
HAVING SUM(Population) > 500000000
ORDER BY Total_Population DESC;


/* =====================================================================
   OBJECTIVE 4: PERFORM ADVANCED DATA ANALYSIS
   (CTEs and window functions need MySQL 8.0 or later)
   ===================================================================== */

-- Task 4.1: Countries with population above 100 million
SELECT Name, Continent, Population
FROM country
WHERE Population > 100000000
ORDER BY Population DESC;

-- Task 4.2: Top 5 most populated countries within each continent
-- PARTITION BY restarts the ranking at 1 for every continent.
-- A window function cannot be used in WHERE, so we rank inside a CTE
-- and filter outside it. Uninhabited territories are excluded.
WITH ranked AS (
    SELECT Continent, Name, Population,
           ROW_NUMBER() OVER (PARTITION BY Continent
                              ORDER BY Population DESC) AS Pop_Rank
    FROM country
    WHERE Population > 0
)
SELECT Continent, Pop_Rank, Name, Population
FROM ranked
WHERE Pop_Rank <= 5
ORDER BY Continent, Pop_Rank;

-- Task 4.3: Each country's % share of its continent's population
-- SUM() OVER gives the continent total without collapsing the rows.
-- NULLIF avoids dividing by zero for Antarctica (population 0).
SELECT Continent, Name, Population,
       ROUND(Population * 100.0
             / NULLIF(SUM(Population) OVER (PARTITION BY Continent), 0), 2)
           AS Pct_Of_Continent
FROM country
ORDER BY Continent, Population DESC;

-- Task 4.4: Countries above the average population of their continent
-- Correlated subquery: the inner query runs for each country's continent.
SELECT c1.Name, c1.Continent, c1.Population
FROM country AS c1
WHERE c1.Population > (SELECT AVG(c2.Population)
                       FROM country AS c2
                       WHERE c2.Continent = c1.Continent)
ORDER BY c1.Continent, c1.Population DESC;


/* =====================================================================
   OBJECTIVE 5: AUTOMATE REGULAR BUSINESS REPORTS
   DELIMITER $$ tells MySQL the procedure ends at $$, not at the first ;
   Select a whole block, from DELIMITER $$ to DELIMITER ; and run it.
   ===================================================================== */

-- Task 5.1: Countries for a selected continent
DROP PROCEDURE IF EXISTS GetCountriesByContinent;
DELIMITER $$
CREATE PROCEDURE GetCountriesByContinent(IN p_continent VARCHAR(20))
BEGIN
    SELECT Name, Region, Population
    FROM country
    WHERE Continent = p_continent
    ORDER BY Name;
END $$
DELIMITER ;

CALL GetCountriesByContinent('Asia');

-- Task 5.2: Top 5 most populated cities for a selected country
DROP PROCEDURE IF EXISTS GetTop5Cities;
DELIMITER $$
CREATE PROCEDURE GetTop5Cities(IN p_country VARCHAR(52))
BEGIN
    SELECT ci.Name AS City, ci.District, ci.Population
    FROM city AS ci
    INNER JOIN country AS co ON ci.CountryCode = co.Code
    WHERE co.Name = p_country
    ORDER BY ci.Population DESC
    LIMIT 5;
END $$
DELIMITER ;

CALL GetTop5Cities('India');

-- Task 5.3: Number of official languages for each country
-- The IsOfficial test sits in ON, not WHERE, so countries with
-- zero official languages still appear, with a count of 0.
DROP PROCEDURE IF EXISTS GetOfficialLanguageCount;
DELIMITER $$
CREATE PROCEDURE GetOfficialLanguageCount()
BEGIN
    SELECT co.Name AS Country,
           COUNT(cl.Language) AS Official_Languages
    FROM country AS co
    LEFT JOIN countrylanguage AS cl
           ON cl.CountryCode = co.Code
          AND cl.IsOfficial = 'T'
    GROUP BY co.Code, co.Name
    ORDER BY Official_Languages DESC, co.Name;
END $$
DELIMITER ;

CALL GetOfficialLanguageCount();

-- Task 5.4: Population summary for a selected continent
DROP PROCEDURE IF EXISTS GetContinentSummary;
DELIMITER $$
CREATE PROCEDURE GetContinentSummary(IN p_continent VARCHAR(20))
BEGIN
    SELECT p_continent               AS Continent,
           COUNT(*)                  AS Total_Countries,
           SUM(Population)           AS Total_Population,
           ROUND(AVG(Population), 0) AS Average_Population,
           MAX(Population)           AS Highest_Population,
           MIN(Population)           AS Lowest_Population
    FROM country
    WHERE Continent = p_continent;
END $$
DELIMITER ;

CALL GetContinentSummary('Asia');
CALL GetContinentSummary('Europe');


/* =====================================================================
   OBJECTIVE 6: MAINTAIN AND TRACK CHANGES IN DATA
   ===================================================================== */

-- Task 6.1: Audit table
-- Note: DROP TABLE clears any history you have already collected.
DROP TABLE IF EXISTS city_population_audit;
CREATE TABLE city_population_audit (
    Audit_ID       INT AUTO_INCREMENT PRIMARY KEY,
    City_ID        INT          NOT NULL,
    City_Name      VARCHAR(35)  NOT NULL,
    Old_Population INT          NOT NULL,
    New_Population INT          NOT NULL,
    Changed_By     VARCHAR(100) NOT NULL,
    Changed_At     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Task 6.2: Trigger that records old and new population
-- OLD = the row before the update, NEW = the row after it.
-- The IF skips updates that leave the population unchanged.
DROP TRIGGER IF EXISTS trg_city_population_update;
DELIMITER $$
CREATE TRIGGER trg_city_population_update
AFTER UPDATE ON city
FOR EACH ROW
BEGIN
    IF OLD.Population <> NEW.Population THEN
        INSERT INTO city_population_audit
            (City_ID, City_Name, Old_Population, New_Population, Changed_By)
        VALUES
            (OLD.ID, OLD.Name, OLD.Population, NEW.Population, USER());
    END IF;
END $$
DELIMITER ;

-- Task 6.3: Update a city and check that the trigger stored the change
-- The increases are made-up test values, not real population data.
SELECT ID, Name, CountryCode, Population
FROM city
WHERE Name IN ('Pune', 'Nagpur') AND CountryCode = 'IND';

UPDATE city SET Population = Population + 50000 WHERE ID = 1034;  -- Pune
UPDATE city SET Population = Population + 25000 WHERE ID = 1034;  -- Pune again
UPDATE city SET Population = Population + 10000 WHERE ID = 1032;  -- Nagpur

SELECT * FROM city_population_audit;   -- Expected: 3 rows

-- Task 6.4: Complete history of city population changes
SELECT a.Audit_ID,
       a.City_Name,
       co.Name AS Country,
       a.Old_Population,
       a.New_Population,
       a.New_Population - a.Old_Population AS Population_Change,
       ROUND((a.New_Population - a.Old_Population) * 100.0
             / NULLIF(a.Old_Population, 0), 2) AS Pct_Change,
       a.Changed_By,
       a.Changed_At
FROM city_population_audit AS a
LEFT JOIN city    AS ci ON ci.ID = a.City_ID
LEFT JOIN country AS co ON co.Code = ci.CountryCode
ORDER BY a.Changed_At DESC, a.Audit_ID DESC;

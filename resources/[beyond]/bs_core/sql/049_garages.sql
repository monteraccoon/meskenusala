-- Garages: stored cars are tied to a garage; a car with no row here is in personal storage and can be taken out at any garage.
CREATE TABLE IF NOT EXISTS `bs_garage_cars` (
    `plate`         VARCHAR(12) NOT NULL,
    `character_id`  INT UNSIGNED NOT NULL,
    `garage_id`     VARCHAR(32) NOT NULL,
    `stored_at`     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`plate`),
    KEY `ix_bs_garage_cars_owner` (`character_id`, `garage_id`)
);

-- Each character has their own tier per garage. Missing row = tier 1.
CREATE TABLE IF NOT EXISTS `bs_garage_tiers` (
    `character_id`  INT UNSIGNED NOT NULL,
    `garage_id`     VARCHAR(32) NOT NULL,
    `tier`          TINYINT UNSIGNED NOT NULL DEFAULT 1,
    `interior`      VARCHAR(32) NULL,
    PRIMARY KEY (`character_id`, `garage_id`)
);

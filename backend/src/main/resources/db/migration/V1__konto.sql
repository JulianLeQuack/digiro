-- Konto und Anmeldung (specs/features/konto/design.md, Datenmodell)

CREATE TABLE konto (
    id                         uuid PRIMARY KEY,
    vorname                    text        NOT NULL,
    nachname                   text        NOT NULL,
    email                      text        NOT NULL UNIQUE,
    mobilnummer                text        NOT NULL UNIQUE,
    -- höchstens ein Gerät je Konto; NULL = kein Gerät gebunden (mehrere NULL sind erlaubt)
    geraet_token_hash          bytea UNIQUE,
    angelegt_am                timestamptz NOT NULL,
    zustimmung_am              timestamptz NOT NULL,
    nutzungsbedingungen_version text       NOT NULL,
    datenschutz_version        text        NOT NULL
);

CREATE TABLE vorgang (
    id               uuid PRIMARY KEY,
    art              text        NOT NULL CHECK (art IN ('registrierung', 'anmeldung')),
    konto_id         uuid REFERENCES konto (id) ON DELETE CASCADE,
    vorname          text,
    nachname         text,
    email            text,
    mobilnummer      text,
    email_bestaetigt boolean     NOT NULL DEFAULT false,
    sms_bestaetigt   boolean     NOT NULL DEFAULT false,
    erstellt_am      timestamptz NOT NULL
);

CREATE TABLE code (
    empfaenger_hash bytea PRIMARY KEY,
    vorgang_id      uuid        NOT NULL REFERENCES vorgang (id) ON DELETE CASCADE,
    kanal           text        NOT NULL CHECK (kanal IN ('email', 'sms')),
    code_hash       bytea       NOT NULL,
    erstellt_am     timestamptz NOT NULL,
    fehlversuche    integer     NOT NULL DEFAULT 0 CHECK (fehlversuche BETWEEN 0 AND 5)
);

CREATE INDEX code_vorgang_kanal ON code (vorgang_id, kanal);

CREATE TABLE versand (
    empfaenger_hash bytea       NOT NULL,
    gesendet_am     timestamptz NOT NULL
);

CREATE INDEX versand_empfaenger ON versand (empfaenger_hash, gesendet_am);

CREATE TABLE sperrlink (
    token_hash        bytea PRIMARY KEY,
    konto_id          uuid        NOT NULL REFERENCES konto (id) ON DELETE CASCADE,
    -- das beim Erzeugen gebundene Gerät (NULL = keins)
    geraet_token_hash bytea,
    erstellt_am       timestamptz NOT NULL,
    benutzt_am        timestamptz
);

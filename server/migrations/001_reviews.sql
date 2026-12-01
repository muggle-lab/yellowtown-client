BEGIN;

CREATE TABLE reviews (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kindergarten_code text NOT NULL CHECK (btrim(kindergarten_code) <> ''),
    author_uid text NOT NULL CHECK (btrim(author_uid) <> ''),
    body text NOT NULL CHECK (btrim(body) <> ''),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX reviews_by_kindergarten ON reviews (kindergarten_code, created_at DESC, id DESC);
CREATE INDEX reviews_by_author ON reviews (author_uid);

CREATE TABLE review_reports (
    review_id bigint NOT NULL REFERENCES reviews (id) ON DELETE CASCADE,
    reporter_uid text NOT NULL CHECK (btrim(reporter_uid) <> ''),
    reason text NOT NULL CHECK (btrim(reason) <> ''),
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (review_id, reporter_uid)
);

COMMIT;

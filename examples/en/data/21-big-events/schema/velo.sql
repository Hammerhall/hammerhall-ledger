-- Schema of the velo dataset. Written by the Ddl program from VeloSchema: don't edit by hand.
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;

CREATE TABLE station (
    id integer PRIMARY KEY,
    name text NOT NULL,
    lat double precision NOT NULL,
    lon double precision NOT NULL,
    docks integer NOT NULL
);
COMMENT ON TABLE station IS 'Bike share stations';
COMMENT ON COLUMN station.id IS 'Station id at the source';
COMMENT ON COLUMN station.name IS 'Name';
COMMENT ON COLUMN station.lat IS 'Latitude, degrees';
COMMENT ON COLUMN station.lon IS 'Longitude, degrees';
COMMENT ON COLUMN station.docks IS 'How many bikes the rack holds';

CREATE TABLE bike (
    id bigint PRIMARY KEY,
    kind text NOT NULL,
    home_station_id integer NOT NULL REFERENCES station (id),
    since date NOT NULL
);
COMMENT ON TABLE bike IS 'Bikes';
COMMENT ON COLUMN bike.id IS 'Bike id';
COMMENT ON COLUMN bike.kind IS 'Kind: classic or electric';
COMMENT ON COLUMN bike.home_station_id IS 'Home station on the day of purchase';
COMMENT ON COLUMN bike.since IS 'In the bike share since';

CREATE TABLE rider (
    id bigint PRIMARY KEY,
    name text NOT NULL,
    joined date NOT NULL
);
COMMENT ON TABLE rider IS 'Riders';
COMMENT ON COLUMN rider.id IS 'Rider id';
COMMENT ON COLUMN rider.name IS 'Name, invented';
COMMENT ON COLUMN rider.joined IS 'Sign-up day';

CREATE TABLE ride (
    id bigint PRIMARY KEY,
    bike_id bigint NOT NULL REFERENCES bike (id),
    rider_id bigint NOT NULL REFERENCES rider (id),
    from_station_id integer NOT NULL REFERENCES station (id),
    to_station_id integer NOT NULL REFERENCES station (id),
    started_at timestamptz NOT NULL,
    ended_at timestamptz NOT NULL,
    price numeric(12,2) NOT NULL
);
COMMENT ON TABLE ride IS 'Rides';
COMMENT ON COLUMN ride.id IS 'Ride id';
COMMENT ON COLUMN ride.bike_id IS 'Bike';
COMMENT ON COLUMN ride.rider_id IS 'Rider';
COMMENT ON COLUMN ride.from_station_id IS 'Taken at';
COMMENT ON COLUMN ride.to_station_id IS 'Returned at';
COMMENT ON COLUMN ride.started_at IS 'Start, UTC';
COMMENT ON COLUMN ride.ended_at IS 'End, UTC';
COMMENT ON COLUMN ride.price IS 'Price with VAT, rubles';

CREATE TABLE home (
    id bigint PRIMARY KEY,
    bike_id bigint NOT NULL REFERENCES bike (id),
    station_id integer NOT NULL REFERENCES station (id),
    valid_from date NOT NULL,
    valid_to date,
    CONSTRAINT home_days CHECK (valid_to > valid_from),
    CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&)
);
COMMENT ON TABLE home IS 'History of home stations';
COMMENT ON COLUMN home.id IS 'Record id';
COMMENT ON COLUMN home.bike_id IS 'Bike';
COMMENT ON COLUMN home.station_id IS 'Home station';
COMMENT ON COLUMN home.valid_from IS 'First day, included';
COMMENT ON COLUMN home.valid_to IS 'End day, excluded; empty means no end';

CREATE TABLE calendar (
    id bigint PRIMARY KEY,
    country text NOT NULL,
    day date NOT NULL,
    kind text NOT NULL,
    basis text,
    CONSTRAINT calendar_once UNIQUE (country, day),
    CONSTRAINT calendar_country CHECK (country ~ '^[A-Z]{2}$'),
    CONSTRAINT calendar_kind CHECK (kind IN ('working', 'weekend', 'holiday', 'day_off', 'working_weekend'))
);
COMMENT ON TABLE calendar IS 'Work calendar';
COMMENT ON COLUMN calendar.id IS 'Row id';
COMMENT ON COLUMN calendar.country IS 'Country, ISO 3166-1, two letters';
COMMENT ON COLUMN calendar.day IS 'Day';
COMMENT ON COLUMN calendar.kind IS 'Kind of day: working, weekend, holiday, day_off, working_weekend';
COMMENT ON COLUMN calendar.basis IS 'What set it; empty for an ordinary day';

CREATE TABLE message (
    id bigint PRIMARY KEY,
    station_id integer NOT NULL REFERENCES station (id),
    received_at timestamptz NOT NULL,
    faulty integer NOT NULL,
    body jsonb NOT NULL,
    CONSTRAINT message_object CHECK (jsonb_typeof(body) = 'object')
);
COMMENT ON TABLE message IS 'Station messages';
COMMENT ON COLUMN message.id IS 'Message id';
COMMENT ON COLUMN message.station_id IS 'Station';
COMMENT ON COLUMN message.received_at IS 'When it arrived, UTC';
COMMENT ON COLUMN message.faulty IS 'How many locks are faulty';
COMMENT ON COLUMN message.body IS 'The whole message, as it came';

CREATE TABLE ping (
    id bigint NOT NULL,
    ride_id bigint NOT NULL REFERENCES ride (id),
    at timestamptz NOT NULL,
    meters integer NOT NULL,
    CONSTRAINT ping_pkey PRIMARY KEY (id, at)
) PARTITION BY RANGE (at);
CREATE TABLE ping_2025_10 PARTITION OF ping FOR VALUES FROM ('2025-10-01T00:00+03:00') TO ('2025-11-01T00:00+03:00');
CREATE TABLE ping_2025_11 PARTITION OF ping FOR VALUES FROM ('2025-11-01T00:00+03:00') TO ('2025-12-01T00:00+03:00');
CREATE TABLE ping_2025_12 PARTITION OF ping FOR VALUES FROM ('2025-12-01T00:00+03:00') TO ('2026-01-01T00:00+03:00');
CREATE TABLE ping_2026_01 PARTITION OF ping FOR VALUES FROM ('2026-01-01T00:00+03:00') TO ('2026-02-01T00:00+03:00');
CREATE TABLE ping_2026_02 PARTITION OF ping FOR VALUES FROM ('2026-02-01T00:00+03:00') TO ('2026-03-01T00:00+03:00');
CREATE TABLE ping_2026_03 PARTITION OF ping FOR VALUES FROM ('2026-03-01T00:00+03:00') TO ('2026-04-01T00:00+03:00');
CREATE TABLE ping_2026_04 PARTITION OF ping FOR VALUES FROM ('2026-04-01T00:00+03:00') TO ('2026-05-01T00:00+03:00');
CREATE TABLE ping_2026_05 PARTITION OF ping FOR VALUES FROM ('2026-05-01T00:00+03:00') TO ('2026-06-01T00:00+03:00');
CREATE TABLE ping_2026_06 PARTITION OF ping FOR VALUES FROM ('2026-06-01T00:00+03:00') TO ('2026-07-01T00:00+03:00');
CREATE TABLE ping_2026_07 PARTITION OF ping FOR VALUES FROM ('2026-07-01T00:00+03:00') TO ('2026-08-01T00:00+03:00');
CREATE TABLE ping_2026_08 PARTITION OF ping FOR VALUES FROM ('2026-08-01T00:00+03:00') TO ('2026-09-01T00:00+03:00');
CREATE TABLE ping_2026_09 PARTITION OF ping FOR VALUES FROM ('2026-09-01T00:00+03:00') TO ('2026-10-01T00:00+03:00');
CREATE TABLE ping_2026_10 PARTITION OF ping FOR VALUES FROM ('2026-10-01T00:00+03:00') TO ('2026-11-01T00:00+03:00');
CREATE TABLE ping_2026_11 PARTITION OF ping FOR VALUES FROM ('2026-11-01T00:00+03:00') TO ('2026-12-01T00:00+03:00');
COMMENT ON TABLE ping IS 'Pings: one per minute of a ride';
COMMENT ON COLUMN ping.id IS 'Ping id';
COMMENT ON COLUMN ping.ride_id IS 'Ride';
COMMENT ON COLUMN ping.at IS 'Moment, UTC';
COMMENT ON COLUMN ping.meters IS 'Meters since the start of the ride';

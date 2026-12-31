-- Schema of the velo dataset. Written by the Ddl program from VeloSchema: don't edit by hand.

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
COMMENT ON COLUMN bike.home_station_id IS 'Home station';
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

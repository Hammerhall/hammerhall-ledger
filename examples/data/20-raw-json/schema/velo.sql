-- Схема набора velo. Написана программой Ddl по описанию VeloSchema: руками не править.
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;

CREATE TABLE station (
    id integer PRIMARY KEY,
    name text NOT NULL,
    lat double precision NOT NULL,
    lon double precision NOT NULL,
    docks integer NOT NULL
);
COMMENT ON TABLE station IS 'Станции проката';
COMMENT ON COLUMN station.id IS 'Номер станции у источника';
COMMENT ON COLUMN station.name IS 'Название';
COMMENT ON COLUMN station.lat IS 'Широта, градусы';
COMMENT ON COLUMN station.lon IS 'Долгота, градусы';
COMMENT ON COLUMN station.docks IS 'Сколько велосипедов вмещает стойка';

CREATE TABLE bike (
    id bigint PRIMARY KEY,
    kind text NOT NULL,
    home_station_id integer NOT NULL REFERENCES station (id),
    since date NOT NULL
);
COMMENT ON TABLE bike IS 'Велосипеды';
COMMENT ON COLUMN bike.id IS 'Номер велосипеда';
COMMENT ON COLUMN bike.kind IS 'Вид: classic или electric';
COMMENT ON COLUMN bike.home_station_id IS 'Станция приписки в день покупки';
COMMENT ON COLUMN bike.since IS 'С какого дня в прокате';

CREATE TABLE rider (
    id bigint PRIMARY KEY,
    name text NOT NULL,
    joined date NOT NULL
);
COMMENT ON TABLE rider IS 'Клиенты';
COMMENT ON COLUMN rider.id IS 'Номер клиента';
COMMENT ON COLUMN rider.name IS 'Имя, выдуманное';
COMMENT ON COLUMN rider.joined IS 'День регистрации';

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
COMMENT ON TABLE ride IS 'Поездки';
COMMENT ON COLUMN ride.id IS 'Номер поездки';
COMMENT ON COLUMN ride.bike_id IS 'Велосипед';
COMMENT ON COLUMN ride.rider_id IS 'Клиент';
COMMENT ON COLUMN ride.from_station_id IS 'Где взяли';
COMMENT ON COLUMN ride.to_station_id IS 'Где вернули';
COMMENT ON COLUMN ride.started_at IS 'Начало, UTC';
COMMENT ON COLUMN ride.ended_at IS 'Конец, UTC';
COMMENT ON COLUMN ride.price IS 'Цена с НДС, рубли';

CREATE TABLE home (
    id bigint PRIMARY KEY,
    bike_id bigint NOT NULL REFERENCES bike (id),
    station_id integer NOT NULL REFERENCES station (id),
    valid_from date NOT NULL,
    valid_to date,
    CONSTRAINT home_days CHECK (valid_to > valid_from),
    CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&)
);
COMMENT ON TABLE home IS 'История приписок';
COMMENT ON COLUMN home.id IS 'Номер записи';
COMMENT ON COLUMN home.bike_id IS 'Велосипед';
COMMENT ON COLUMN home.station_id IS 'За какой станцией числится';
COMMENT ON COLUMN home.valid_from IS 'Первый день, входит';
COMMENT ON COLUMN home.valid_to IS 'День конца, не входит; пусто — конца нет';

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
COMMENT ON TABLE calendar IS 'Производственный календарь';
COMMENT ON COLUMN calendar.id IS 'Номер строки';
COMMENT ON COLUMN calendar.country IS 'Страна, ISO 3166-1, две буквы';
COMMENT ON COLUMN calendar.day IS 'День';
COMMENT ON COLUMN calendar.kind IS 'Вид дня: working, weekend, holiday, day_off, working_weekend';
COMMENT ON COLUMN calendar.basis IS 'Чем назначен; пусто — день обычный';

CREATE TABLE message (
    id bigint PRIMARY KEY,
    station_id integer NOT NULL REFERENCES station (id),
    received_at timestamptz NOT NULL,
    faulty integer NOT NULL,
    body jsonb NOT NULL,
    CONSTRAINT message_object CHECK (jsonb_typeof(body) = 'object')
);
COMMENT ON TABLE message IS 'Сообщения станций';
COMMENT ON COLUMN message.id IS 'Номер сообщения';
COMMENT ON COLUMN message.station_id IS 'Станция';
COMMENT ON COLUMN message.received_at IS 'Когда дошло, UTC';
COMMENT ON COLUMN message.faulty IS 'Сколько замков не работает';
COMMENT ON COLUMN message.body IS 'Сообщение целиком, как пришло';

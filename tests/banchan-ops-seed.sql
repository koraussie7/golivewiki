reset role;
alter table public.cities           disable row level security;
alter table public.sellers          disable row level security;
alter table public.dishes           disable row level security;
alter table public.dish_offers      disable row level security;
alter table public.banchan_preorders disable row level security;

insert into public.cities(id,country_code,name,timezone,latitude,longitude) values
 ('c0000000-0000-0000-0000-000000000001','KR','서울','Asia/Seoul',37.5665,126.9780),
 ('c0000000-0000-0000-0000-000000000002','KR','부산','Asia/Seoul',35.1796,129.0756)
 on conflict (id) do nothing;

insert into public.sellers(id,owner_user_id,city_id,name,public_address,latitude,longitude,approval_status,approved_at,created_at) values
 ('50000000-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','c0000000-0000-0000-0000-000000000001','서울치킨','서울시 강남구',37.4979,127.0276,'approved',now()-interval '20 days',now()-interval '20 days'),
 ('50000000-0000-0000-0000-000000000002','11111111-1111-1111-1111-111111111111','c0000000-0000-0000-0000-000000000002','부산반찬','부산시 해운대구',35.1631,129.1635,'approved',now()-interval '5 days',now()-interval '5 days')
 on conflict (id) do nothing;

insert into public.dishes(id,seller_id,name,category,status) values
 ('d0000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001','오늘의 치킨','chicken','active'),
 ('d0000000-0000-0000-0000-000000000002','50000000-0000-0000-0000-000000000002','멸치볶음','banchan','active')
 on conflict (id) do nothing;

insert into public.dish_offers(id,dish_id,service_date,currency,unit_price_minor,currency_exponent,order_deadline,pickup_start,pickup_end,pickup_place,min_qty,max_qty,status) values
 ('0f000000-0000-0000-0000-000000000001','d0000000-0000-0000-0000-000000000001',current_date-2,'KRW',15000,0,now()-interval '3 days',now()-interval '2 days',now()-interval '2 days'+interval '4 hours','서울시 강남구 1층',1,20,'closed'),
 ('0f000000-0000-0000-0000-000000000002','d0000000-0000-0000-0000-000000000002',current_date-1,'KRW',6000,0,now()-interval '2 days',now()-interval '1 days',now()-interval '1 days'+interval '4 hours','서울시 강남구 1층',1,20,'closed')
 on conflict (id) do nothing;

insert into public.banchan_preorders(offer_id,user_id,qty,reservation_code,order_status,payment_status,unit_price_minor_snapshot,currency_snapshot,currency_exponent_snapshot,contact_method,contact_value,created_at,collected_at,cancelled_at) values
 ('0f000000-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111',2,'R-001','collected','paid',15000,'KRW',0,'phone','010-0000-0000',now()-interval '2 days',now()-interval '2 days',null),
 ('0f000000-0000-0000-0000-000000000001','22222222-2222-2222-2222-222222222222',1,'R-002','collected','unpaid',15000,'KRW',0,'phone','010-0000-0000',now()-interval '2 days',now()-interval '2 days',null),
 ('0f000000-0000-0000-0000-000000000001','33333333-3333-3333-3333-333333333333',1,'R-003','no_show','unpaid',15000,'KRW',0,'phone','010-0000-0000',now()-interval '2 days',null,null),
 ('0f000000-0000-0000-0000-000000000002','44444444-4444-4444-4444-444444444444',3,'R-004','collected','paid',6000,'KRW',0,'phone','010-0000-0000',now()-interval '1 days',now()-interval '1 days',null),
 ('0f000000-0000-0000-0000-000000000002','55555555-5555-5555-5555-555555555555',1,'R-005','cancelled','unpaid',6000,'KRW',0,'phone','010-0000-0000',now()-interval '1 days',null,now()-interval '1 days');

-- ---------------------------------------------------------------------------
-- 결함 1 회귀 방지: "예약이 전혀 없는 판매자" 를 넣는다.
--   서울치킨(2일 전) · 부산반찬(1일 전) 이 예약을 가지는 동안
--   대구분식(오늘-3) 은 가게·메뉴·공고만 있고 예약은 0건이다.
--   기대:
--     active_sellers          = 2  (예약이 있는 가게만)
--     active_sellers_per_day  = 1  (2일 전 1곳, 1일 전 1곳 → 평균 1)
--   만약 누적 distinct 를 "일일" 로 쓰면 둘 다 2 가 되어 이 검사가 깨진다.
-- ---------------------------------------------------------------------------
insert into public.cities(id,country_code,name,timezone,latitude,longitude) values
 ('c0000000-0000-0000-0000-000000000003','KR','대구','Asia/Seoul',35.8714,128.6014)
 on conflict (id) do nothing;

insert into public.sellers(id,owner_user_id,city_id,name,public_address,latitude,longitude,approval_status,approved_at,created_at) values
 ('50000000-0000-0000-0000-000000000003','11111111-1111-1111-1111-111111111111','c0000000-0000-0000-0000-000000000003','대구분식','대구시 중구',35.8693,128.6060,'approved',now()-interval '3 days',now()-interval '3 days')
 on conflict (id) do nothing;

insert into public.dishes(id,seller_id,name,category,status) values
 ('d0000000-0000-0000-0000-000000000003','50000000-0000-0000-0000-000000000003','어묵볶음','banchan','active')
 on conflict (id) do nothing;

-- 공고는 있으나 예약은 없다
insert into public.dish_offers(id,dish_id,service_date,currency,unit_price_minor,currency_exponent,order_deadline,pickup_start,pickup_end,pickup_place,min_qty,max_qty,status) values
 ('0f000000-0000-0000-0000-000000000003','d0000000-0000-0000-0000-000000000003',current_date-3,'KRW',5000,0,now()-interval '4 days',now()-interval '3 days',now()-interval '3 days'+interval '4 hours','대구시 중구 1층',1,20,'closed')
 on conflict (id) do nothing;

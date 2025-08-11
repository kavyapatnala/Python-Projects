use sellercentral;

with upc_count as
(select seller_id, 
l.upc, 
l.created_at,
row_number() over(partition by l.upc order by created_at asc) ranking
from listings l 
where l.created_at>=current_date()-7
order by l.upc, created_at asc),

asset_rule as
(select seller_id,
sum((case when ranking=1 then 0 else 1 end)) asset_score
from upc_count 
group by seller_id
order by asset_score desc),

refund_cancel_rule as 
(select seller_id, 
count(order_id) order_number,
sum(case when status in ('cancelled','refunded') then 1 else 0 end) order_status_count
from 
orders 
where created_at>=current_date()-14
group by seller_id),

price_outlier_rule as 
(select seller_id, 
sum(case when l.price<=0.7*c.median_price or l.price>=2.5*c.median_price then 1 else 0 end) price_threshold
from listings l 
join categories c on l.category_id=c.category_id
where l.created_at>=current_date()-30
group by seller_id),

velocity_spike_rule as 
(select s.seller_id, 
count(l.listing_id) listing_count
from sellers s
join listings l on s.seller_id=l.seller_id
where s.created_at>=current_date()-30
and l.created_at >= NOW()- Interval 24 hour
group by s.seller_id),

geo_data as 
(select l.seller_id, 
l.login_at, 
l.ip_country,
s.kyc_country,
row_number() over(partition by seller_id order by login_at desc) ranking,
(case when l.ip_country=s.kyc_country then 0 else 1 end) geo_tag
from logins l 
join sellers s on s.seller_id=l.seller_id),

geo_rule as 
(select seller_id, sum(geo_tag) geo_count
from geo_data 
where ranking<=3
group by seller_id)


select g.seller_id, 
COALESCE(g.geo_count,0) geo_count,
COALESCE(v.listing_count,0) listing_count,
COALESCE(price_threshold,0) price_threshold,
COALESCE(order_status_count, 0) order_status_count,
COALESCE(a.asset_score,0) asset_score,
COALESCE(g.geo_count,0)*0.05+ COALESCE(v.listing_count,0)*0.2+ COALESCE(price_threshold,0)*0.3+
COALESCE(order_status_count, 0)*0.15+COALESCE(a.asset_score,0)*0.3 risk_score
from geo_rule g
left join velocity_spike_rule v on g.seller_id=v.seller_id
left join price_outlier_rule p on g.seller_id=p.seller_id
left join refund_cancel_rule r on g.seller_id=r.seller_id
left join asset_rule a on g.seller_id=a.seller_id
order by risk_score desc;





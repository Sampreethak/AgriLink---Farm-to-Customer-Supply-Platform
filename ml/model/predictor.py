import os
import sys
import json
import pandas as pd
import numpy as np
from collections import defaultdict

# Add parent directory to sys.path so agri_recommender can be imported cleanly
ml_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ml_dir not in sys.path:
    sys.path.insert(0, ml_dir)

try:
    from agri_recommender.data_loader import build_purchase_data, build_listing_catalog, build_interactions, load_customer_tables
    from agri_recommender.buy_again import generate_buy_again
    from agri_recommender.fp_growth import train_fp_growth, recommend_for_basket
    from agri_recommender.collaborative_filtering import recommend_for_customer
    from agri_recommender.replacement import recommend_replacements
    from agri_recommender.customer_hybrid import build_customer_hybrid
    from agri_recommender.farmer_recommendation import recommend_crops_for_farmer
    from agri_recommender.aggregator_matching import recommend_supplier_listings
    # New recommendation modules (4 extended approaches)
    from agri_recommender.next_basket import predict_next_basket
    from agri_recommender.recency_weighted import recency_weighted_recommendations
    from agri_recommender.price_aware import price_aware_recommendations_api as price_aware_recommendations
    from agri_recommender.local_popularity import local_popularity_recommendations
    REC_ENGINE_AVAILABLE = True
except Exception as e:
    print(f"[Warning] Error loading agri_recommender package: {e}")
    REC_ENGINE_AVAILABLE = False

# Supabase connection (optional, for recommendation event logging)
try:
    SUPABASE_URL = os.getenv("SUPABASE_URL", "https://nxwhnbejvwxiuekhtmpm.supabase.co")
    SUPABASE_ANON_KEY = os.getenv("SUPABASE_ANON_KEY", "sb_publishable__NSFd-NXvWsSDms7aE1tJQ_uziQLZO7")
    _SUPABASE_HEADERS = {
        "apikey": SUPABASE_ANON_KEY,
        "Authorization": f"Bearer {SUPABASE_ANON_KEY}",
        "Content-Type": "application/json",
        "Prefer": "return=minimal"
    }
except Exception:
    SUPABASE_URL = None
    _SUPABASE_HEADERS = {}


class RecommendationPredictor:
    """
    AgriLink Unified Recommendation Engine (Production ML Predictor)
    Integrates AgriLink_Recommendation_Code wired directly to synthetic database tables.

    Provides recommendations for:
    - Customer (Buy Again, FP-Growth Market Basket, User-Based CF, Out-of-Stock Replacements)
    - Farmer (Demand gap, predicted APMC price, and crop opportunity ranking)
    - Aggregator (Supplier crop matching by quantity, quality grade, rating, and price)
    """

    def __init__(self):
        self.purchase_data = None
        self.catalog = None
        self.interactions = None
        self.tables = None
        self.fp_rules = None
        self.fp_freq = None

        # Real-time session interactions recorded in memory
        self.dynamic_interactions = defaultdict(list)
        self.dynamic_purchases = defaultdict(lambda: defaultdict(lambda: {"count": 0, "total_qty": 0.0, "days_ago": 0}))

        # Track newly registered customers for cold-start handling
        self.new_customer_registry = set()  # customer_ids registered in this session

        self.load_dataset()

    def is_new_customer(self, customer_id: str) -> bool:
        """Detect if a customer is new (no purchase history or just registered)."""
        c_str = str(customer_id)
        if c_str in self.new_customer_registry:
            return True
        if self.purchase_data is None or self.purchase_data.empty:
            return True
        customer_orders = self.purchase_data[self.purchase_data["customer_id"].astype(str) == c_str]
        return customer_orders.empty

    def register_new_customer(self, customer_id: str, region: str = "bengaluru"):
        """Called when a new customer registers — seeds cold-start state."""
        c_str = str(customer_id)
        self.new_customer_registry.add(c_str)
        # Sync registration event to Supabase
        self._sync_event_to_supabase("user_interaction", {
            "customer_id": c_str,
            "interaction_type": "REGISTER",
            "interaction_weight": 0.0,
            "region": region
        })
        print(f"[ML] Cold-start initialized for new customer: {c_str}")
        return {"status": "cold_start_initialized", "customer_id": c_str, "mode": "popularity_based"}

    def _sync_event_to_supabase(self, table: str, payload: dict):
        """Asynchronously sync an event record to Supabase PostgreSQL."""
        try:
            import requests
            if SUPABASE_URL:
                requests.post(
                    f"{SUPABASE_URL}/rest/v1/{table}",
                    headers=_SUPABASE_HEADERS,
                    json=payload,
                    timeout=2
                )
        except Exception as e:
            # Non-blocking: silently fail if Supabase is unreachable
            pass

    def load_dataset(self):
        if not REC_ENGINE_AVAILABLE:
            print("[Warning] agri_recommender not available. Operating in fallback mode.")
            return

        try:
            self.tables = load_customer_tables()
            self.purchase_data = build_purchase_data()
            self.catalog = build_listing_catalog()
            self.interactions = build_interactions()

            # Pre-train FP-Growth rules on dataset
            if not self.purchase_data.empty:
                self.fp_freq, self.fp_rules, _ = train_fp_growth(self.purchase_data)

            print(f"[OK] Recommendation Engine initialized with {len(self.purchase_data)} purchases, {len(self.catalog)} catalog items, and {len(self.interactions)} interactions.")
        except Exception as e:
            print(f"[Warning] Failed to load dataset tables for Recommendation Engine: {e}")

    def log_interaction(
        self,
        customer_id: str,
        listing_id: str,
        interaction_type: str = "VIEW",
        quantity: float = 2.0,
        crop_name: str = None,
        unit_price_override: float = None,
    ):
        """Record real-time customer activity and dynamic cart/order state."""
        c_str = str(customer_id)
        l_str = str(listing_id)
        i_type = interaction_type.upper()
        weight = {"VIEW": 1.0, "SEARCH": 1.0, "WISHLIST": 2.0, "ADD_TO_CART": 5.0, "CART": 5.0, "RATING": 4.0, "PURCHASE": 10.0}.get(i_type, 1.0)

        # Resolve catalog row by listing_id, crop_name, title, or partial crop match
        resolved_listing_id = l_str
        resolved_crop = (crop_name or l_str).strip()
        resolved_price = float(unit_price_override or 30.0)
        matched_row = None

        if self.catalog is not None and not self.catalog.empty:
            listing_row = self.catalog[self.catalog["listing_id"].astype(str) == l_str]
            if listing_row.empty and resolved_crop:
                listing_row = self.catalog[self.catalog["crop_name"].astype(str).str.lower() == resolved_crop.lower()]
            if listing_row.empty and "title" in self.catalog.columns and resolved_crop:
                listing_row = self.catalog[self.catalog["title"].astype(str).str.lower() == resolved_crop.lower()]
            if listing_row.empty and resolved_crop:
                l_low = resolved_crop.lower()
                for _, row in self.catalog.iterrows():
                    cn = str(row.get("crop_name", "")).strip()
                    if cn and (cn.lower() in l_low or l_low in cn.lower()):
                        listing_row = self.catalog[self.catalog["listing_id"].astype(str) == str(row.get("listing_id"))]
                        break
            if not listing_row.empty:
                matched_row = listing_row.iloc[0]
                resolved_crop = str(matched_row.get("crop_name", resolved_crop))
                resolved_listing_id = str(matched_row.get("listing_id", l_str))
                if unit_price_override is None:
                    resolved_price = float(matched_row.get("price_per_unit", 30.0) or 30.0)

        self.dynamic_interactions[c_str].append({
            "listing_id": resolved_listing_id,
            "type": i_type,
            "weight": weight
        })

        # Append to live interactions DataFrame if available
        if self.interactions is not None:
            new_row = pd.DataFrame([{
                "customer_id": c_str,
                "listing_id": resolved_listing_id,
                "interaction_type": i_type,
                "interaction_weight": weight,
                "created_at": pd.Timestamp.now(tz="UTC")
            }])
            self.interactions = pd.concat([self.interactions, new_row], ignore_index=True)

        if i_type == "PURCHASE":
            c_name = resolved_crop or l_str
            entry = self.dynamic_purchases[c_str][c_name]
            entry["count"] += 1
            entry["total_qty"] += float(quantity or 1.0)
            entry["days_ago"] = 0
            entry["listing_id"] = resolved_listing_id
            entry["price"] = resolved_price

            # Append to live purchase_data so Buy Again, FP-Growth, and CF reflect the order immediately
            if self.purchase_data is not None:
                crop_id_val = str(matched_row.get("crop_id", c_name.lower())) if matched_row is not None else c_name.lower()
                new_purchase = pd.DataFrame([{
                    "order_item_id": f"live-{pd.Timestamp.now().value}",
                    "order_id": f"ord-{pd.Timestamp.now().value}",
                    "listing_id": resolved_listing_id,
                    "quantity_item": float(quantity or 1.0),
                    "unit_price": resolved_price,
                    "customer_id": c_str,
                    "order_status": "DELIVERED",
                    "created_at": pd.Timestamp.now(tz="UTC"),
                    "price_per_unit": resolved_price,
                    "crop_id": crop_id_val,
                    "crop_name": c_name,
                    "quantity": float(quantity or 1.0),
                    "status": "AVAILABLE",
                }])
                self.purchase_data = pd.concat([self.purchase_data, new_purchase], ignore_index=True)

        return {"status": "success", "customer_id": customer_id, "listing_id": resolved_listing_id, "interaction_type": i_type}

    _CROP_IMAGE_MAP = {
        "tomato": "https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500",
        "onion": "https://images.unsplash.com/photo-1618512496248-a07fe83aa8cf?w=500",
        "potato": "https://images.unsplash.com/photo-1518977676601-b53f82aba655?w=500",
        "carrot": "https://images.unsplash.com/photo-1598170845058-12f6a67a9657?w=500",
        "cabbage": "https://images.unsplash.com/photo-1594282486552-05b4d80fbb9f?w=500",
        "ragi": "https://thumb.wikimedia.org/wikipedia/commons/thumb/6/6c/Finger_millet_3_11-21-02.jpg/330px-Finger_millet_3_11-21-02.jpg",
        "wheat": "https://images.unsplash.com/photo-1574323347407-f5e1ad6d020b?w=500",
        "rice": "https://images.unsplash.com/photo-1586201375761-83865001e31c?w=500",
        "apple": "https://images.unsplash.com/photo-1560806887-1e4cd0b6cbd6?w=500",
        "banana": "https://images.unsplash.com/photo-1571771894821-ce9b6c11b08e?w=500",
        "honey": "https://images.unsplash.com/photo-1558642452-9d2a7deb7f62?w=500",
        "garlic": "https://images.unsplash.com/photo-1540148426945-6cf22a6b2383?w=500",
        "ginger": "https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ad/Fresh_Ginger_Root.jpg/500px-Fresh_Ginger_Root.jpg",
        "mango": "https://thumb.wikimedia.org/wikipedia/commons/thumb/7/74/Mangos_-_single_and_halved.jpg/330px-Mangos_-_single_and_halved.jpg",
        "papaya": "https://images.unsplash.com/photo-1526318897912-3283331804f1?w=500",
        "pomegranate": "https://images.unsplash.com/photo-1553530666-ba11a7da3888?w=500",
        "grapes": "https://images.unsplash.com/photo-1537640538966-79f369143f8f?w=500",
        "chilli": "https://thumb.wikimedia.org/wikipedia/commons/thumb/1/15/Serranochilis.jpg/330px-Serranochilis.jpg",
        "capsicum": "https://images.unsplash.com/photo-1563565375-f3fdfdbefa83?w=500",
        "palak": "https://images.unsplash.com/photo-1576045057995-568f588f82fb?w=500",
        "spinach": "https://images.unsplash.com/photo-1576045057995-568f588f82fb?w=500",
        "coriander": "https://images.unsplash.com/photo-1608797178974-15b35a6018b3?w=500",
        "mint": "https://images.unsplash.com/photo-1628556270448-4d4e4148e1b1?w=500",
        "peas": "https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/Doperwt_rijserwt_peulen_Pisum_sativum.jpg/330px-Doperwt_rijserwt_peulen_Pisum_sativum.jpg",
    }

    @classmethod
    def _resolve_crop_image(cls, crop_name: str, provided_url: str = None) -> str:
        c_low = (crop_name or "").strip().lower()
        broken_ids = (
            "photo-1615485290382",
            "photo-1588252303782",
            "photo-1587735243615",
        )
        default_tomato = "photo-1592924357228-91a4daadcfea"
        is_default_tomato = default_tomato in (provided_url or "") and "tomato" not in c_low
        is_known_broken = any(b in (provided_url or "") for b in broken_ids)
        if provided_url and not is_default_tomato and not is_known_broken:
            return provided_url
        for k, url in cls._CROP_IMAGE_MAP.items():
            if k in c_low:
                return url
        return provided_url or cls._CROP_IMAGE_MAP["tomato"]

    def _format_listing_record(self, row, default_type="RECOMMENDED", default_badge="Recommended"):
        """Format a DataFrame row or dict into standard API response dict."""
        if isinstance(row, dict):
            d = dict(row)
        else:
            d = row.to_dict()

        crop_label = str(d.get("crop_name") or d.get("title") or "Produce")
        return {
            "id": d.get("listing_id") or d.get("id") or 101,
            "listing_id": str(d.get("listing_id") or d.get("id") or 101),
            "farmer_name": d.get("farmer_name") or d.get("farmer_id") or "Mandya Local Farmer",
            "title": d.get("title") or f"Fresh Farm {d.get('crop_name', 'Produce')}",
            "crop_name": d.get("crop_name") or "Produce",
            "category_id": d.get("category_id") or 1,
            "description": d.get("description") or f"Direct farm harvest from Mandya-Bengaluru agro belt.",
            "price_per_unit": float(d.get("price_per_unit") or d.get("unit_price") or 30.0),
            "unit": d.get("unit") or "kg",
            "available_quantity": float(d.get("quantity") or d.get("available_quantity") or 100.0),
            "is_organic": bool(d.get("is_organic") if d.get("is_organic") is not None else True),
            "grade": d.get("grade") or "A",
            "rating_avg": float(d.get("rating_avg") or 4.8),
            "rating_count": int(d.get("rating_count") or 45),
            "status": d.get("status") or "AVAILABLE",
            "image_url": self._resolve_crop_image(crop_label, d.get("image_url")),
            "score": round(float(d.get("score") or d.get("final_score") or d.get("match_score") or 0.85), 4),
            "recommendation_type": d.get("recommendation_type") or default_type,
            "reason": d.get("reason") or "Top pick for your farm produce needs.",
            "badge": d.get("badge") or default_badge
        }

    def get_buy_again(self, customer_id: str, top_k: int = 4):
        """Model 1: Buy Again (Recency + Frequency + Quantity)"""
        c_str = str(customer_id)
        results = []
        seen_crops = set()

        # 1. Prioritize live/PostgreSQL-persisted dynamic_purchases ranked by order count & quantity
        dyn = self.dynamic_purchases.get(c_str, {})
        if dyn and self.catalog is not None and not self.catalog.empty:
            sorted_dyn = sorted(
                dyn.items(),
                key=lambda kv: (-int(kv[1].get("count", 0)), -float(kv[1].get("total_qty", 0.0))),
            )
            for c_name, info in sorted_dyn:
                if len(results) >= top_k:
                    break
                lid = str(info.get("listing_id") or "")
                cat_match = self.catalog[self.catalog["listing_id"].astype(str) == lid] if lid else pd.DataFrame()
                if cat_match.empty:
                    cat_match = self.catalog[self.catalog["crop_name"].astype(str).str.lower() == c_name.lower()]
                if cat_match.empty:
                    cat_match = self.catalog[self.catalog["crop_name"].astype(str).str.lower().apply(lambda x: x in c_name.lower() or c_name.lower() in x)]
                if not cat_match.empty:
                    row_d = cat_match.iloc[0].to_dict()
                    row_d["score"] = min(0.99, 0.70 + 0.05 * int(info.get("count", 1)))
                    row_d["reason"] = f"Ordered {info['count']} time(s) ({info['total_qty']:.1f} kg total) — ranked by recency & frequency"
                    rec = self._format_listing_record(row_d, default_type="BUY_AGAIN", default_badge=f"Ordered {info['count']}x")
                else:
                    rec = self._format_listing_record(
                        {
                            "listing_id": lid or c_name,
                            "crop_name": c_name,
                            "title": f"Fresh {c_name}",
                            "price_per_unit": info.get("price", 30.0),
                            "score": min(0.99, 0.70 + 0.05 * int(info.get("count", 1))),
                            "reason": f"Ordered {info['count']} time(s) ({info['total_qty']:.1f} kg total)",
                        },
                        default_type="BUY_AGAIN",
                        default_badge=f"Ordered {info['count']}x",
                    )
                crop_key = str(rec.get("crop_name", "")).strip().lower()
                if crop_key and crop_key not in seen_crops:
                    seen_crops.add(crop_key)
                    results.append(rec)

        # 2. Merge with generate_buy_again on full purchase_data
        if len(results) < top_k and self.purchase_data is not None and not self.purchase_data.empty:
            try:
                recs = generate_buy_again(self.purchase_data, customer_id=c_str, top_n=top_k * 2)
                if not recs.empty:
                    joined = recs.merge(self.catalog, on="listing_id", how="left", suffixes=("", "_cat"))
                    for _, r in joined.iterrows():
                        if len(results) >= top_k:
                            break
                        rec = self._format_listing_record(r, default_type="BUY_AGAIN", default_badge="Ordered Previously")
                        crop_key = str(rec.get("crop_name", "")).strip().lower()
                        if crop_key and crop_key not in seen_crops:
                            seen_crops.add(crop_key)
                            results.append(rec)
            except Exception as e:
                print(f"Error in generate_buy_again: {e}")

        # 3. Pad remaining slots with catalog staples (skipping already included crops)
        if len(results) < top_k and self.catalog is not None and not self.catalog.empty:
            for _, r in self.catalog.iterrows():
                if len(results) >= top_k:
                    break
                rec = self._format_listing_record(r, default_type="BUY_AGAIN_POPULAR", default_badge="Daily Staple")
                crop_key = str(rec.get("crop_name", "")).strip().lower()
                if crop_key not in seen_crops:
                    seen_crops.add(crop_key)
                    results.append(rec)
        return results[:top_k]

    def get_you_may_also_want(self, customer_id: str = None, cart_crops: list = None, top_k: int = 4):
        """Model 2: You May Also Want (FP-Growth Market Basket Association Rules)"""
        active_basket = [c.strip() for c in cart_crops if c.strip()] if cart_crops else []
        c_str = str(customer_id) if customer_id else ""

        if not active_basket and c_str and c_str in self.dynamic_purchases:
            sorted_dyn = sorted(
                self.dynamic_purchases[c_str].items(),
                key=lambda kv: (-int(kv[1].get("count", 0)), -float(kv[1].get("total_qty", 0.0))),
            )
            active_basket = [k for k, _ in sorted_dyn[:3]]

        if not active_basket and customer_id and self.purchase_data is not None:
            c_orders = self.purchase_data[self.purchase_data["customer_id"].astype(str) == c_str]
            if not c_orders.empty:
                active_basket = list(c_orders["crop_name"].dropna().unique())[:3]

        if not active_basket:
            active_basket = ["Tomato", "Onion"]

        if self.fp_rules is not None:
            try:
                recs = recommend_for_basket(active_basket, self.fp_rules, top_n=top_k)
                if not recs.empty:
                    # Match crop_name to available catalog listings
                    res = []
                    for _, r in recs.iterrows():
                        c_name = r.get("crop_name")
                        matching_catalog = self.catalog[self.catalog["crop_name"].astype(str).str.lower() == str(c_name).lower()] if self.catalog is not None else pd.DataFrame()
                        if not matching_catalog.empty:
                            cat_row = matching_catalog.iloc[0].to_dict()
                            cat_row.update(r.to_dict())
                            res.append(self._format_listing_record(cat_row, default_type="ASSOCIATION", default_badge="Frequently Bought Together"))
                    if res:
                        return res[:top_k]
            except Exception as e:
                print(f"Error in recommend_for_basket: {e}")

        # Fallback: recommend catalog items NOT already in active_basket
        if self.catalog is not None and not self.catalog.empty:
            basket_low = {b.lower() for b in active_basket}
            filtered = self.catalog[~self.catalog["crop_name"].astype(str).str.lower().isin(basket_low)]
            sample = (filtered if not filtered.empty else self.catalog).head(top_k)
            return [self._format_listing_record(r, default_type="ASSOCIATION_POPULAR", default_badge="Pairs With Your Orders") for _, r in sample.iterrows()]
        return []

    def get_picked_for_you(self, customer_id: str, top_k: int = 4):
        """Model 3: Picked For You (User-Based Collaborative Filtering via Cosine Similarity)"""
        c_str = str(customer_id)
        if self.interactions is not None and not self.interactions.empty and self.catalog is not None:
            try:
                recs = recommend_for_customer(c_str, self.interactions, self.catalog, top_n=top_k)
                if not recs.empty:
                    joined = recs.merge(self.catalog, on="listing_id", how="left", suffixes=("", "_cat"))
                    res = []
                    for _, r in joined.iterrows():
                        res.append(self._format_listing_record(r, default_type="COLLABORATIVE", default_badge="Preferred by Similar Buyers"))
                    return res
            except Exception as e:
                print(f"Error in recommend_for_customer: {e}")

        if self.catalog is not None and not self.catalog.empty:
            bought_low = {k.lower() for k in self.dynamic_purchases.get(c_str, {}).keys()}
            cat = self.catalog.sort_values("rating_avg", ascending=False)
            if bought_low:
                unbought = cat[~cat["crop_name"].astype(str).str.lower().isin(bought_low)]
                if not unbought.empty:
                    cat = unbought
            sample = cat.head(top_k)
            return [self._format_listing_record(r, default_type="TOP_RATED", default_badge="New Pick For You" if bought_low else "Top Rated in North BLR") for _, r in sample.iterrows()]
        return []

    def get_customer_home_dashboard(self, customer_id: str, cart_crops: list = None):
        """Unified Customer Home Dashboard Endpoint (All 3 models in single payload)"""
        buy_again = self.get_buy_again(customer_id, top_k=4)
        picked_for_you = self.get_picked_for_you(customer_id, top_k=4)
        you_may_also_want = self.get_you_may_also_want(customer_id, cart_crops=cart_crops, top_k=4)

        return {
            "customer_id": str(customer_id),
            "location": "North Bengaluru & Mandya Corridor",
            "active_cart": cart_crops or [],
            "sections": {
                "buy_again": {
                    "model_name": "Buy Again (Recency + Frequency + Quantity Scoring)",
                    "title": "🔄 BUY AGAIN",
                    "subtitle": "Your frequent & recent farm picks",
                    "items": buy_again
                },
                "picked_for_you": {
                    "model_name": "User-Based Collaborative Filtering (Cosine Similarity)",
                    "title": "❤️ PICKED FOR YOU",
                    "subtitle": "Personalized for you based on similar customer profiles",
                    "items": picked_for_you
                },
                "you_may_also_want": {
                    "model_name": "Market Basket Association (FP-Growth Lift Engine)",
                    "title": "🛒 YOU MAY ALSO WANT",
                    "subtitle": "Commonly bought together with your basket",
                    "items": you_may_also_want
                }
            }
        }

    def get_replacement_listings(self, listing_id: str, top_k: int = 3):
        """Replacement recommendations for out-of-stock or alternative listings."""
        if self.catalog is not None and not self.catalog.empty:
            try:
                recs = recommend_replacements(listing_id, self.catalog, top_n=top_k)
                if not recs.empty:
                    return [self._format_listing_record(r, default_type="REPLACEMENT", default_badge="Same Crop Alternative") for _, r in recs.iterrows()]
            except Exception as e:
                print(f"Error in recommend_replacements: {e}")

        # Fallback
        if self.catalog is not None:
            sample = self.catalog.head(top_k)
            return [self._format_listing_record(r, default_type="REPLACEMENT_ALT", default_badge="Available Alternative") for _, r in sample.iterrows()]
        return []

    def get_farmer_recommendations(self, farmer_id: str, top_k: int = 10):
        """Farmer Crop Opportunity Recommendations (Demand gap & APMC predicted price)"""
        f_str = str(farmer_id)
        if self.purchase_data is not None and self.tables is not None:
            try:
                inventory = self.tables.get("inventory", pd.DataFrame())
                farmers = self.tables.get("farmers", pd.DataFrame())
                pricing_log = self.tables.get("pricing_log", pd.DataFrame())
                recs = recommend_crops_for_farmer(f_str, self.purchase_data, inventory, farmers, pricing_log, top_n=top_k)
                if not recs.empty:
                    return recs.to_dict(orient="records")
            except Exception as e:
                print(f"Error in recommend_crops_for_farmer: {e}")

        # Fallback
        return [
            {
                "crop_id": "abef6b46-97a3-4d47-847a-0a058895e915",
                "crop_name": "Tomato",
                "quantity_demand": 1500.0,
                "available_supply": 400.0,
                "supply_gap": 1100.0,
                "predicted_price": 42.50,
                "opportunity_score": 0.92,
                "recommendation_type": "FARMER_CROP_OPPORTUNITY",
                "reason": "High demand gap in North Bengaluru (1100 kg unmet) • Predicted APMC Price: ₹42.50/kg"
            },
            {
                "crop_id": "cd000000-0000-0000-0000-000000000002",
                "crop_name": "Onion",
                "quantity_demand": 2000.0,
                "available_supply": 800.0,
                "supply_gap": 1200.0,
                "predicted_price": 35.00,
                "opportunity_score": 0.88,
                "recommendation_type": "FARMER_CROP_OPPORTUNITY",
                "reason": "High demand gap in Mandya corridor (1200 kg unmet) • Predicted APMC Price: ₹35.00/kg"
            }
        ]

    def get_aggregator_matches(self, crop_name: str, required_quantity: float = 500.0, top_k: int = 10):
        """Aggregator Supplier Matching for bulk procurement."""
        if self.catalog is not None and not self.catalog.empty:
            try:
                recs = recommend_supplier_listings(crop_name, required_quantity, self.catalog, top_n=top_k)
                if not recs.empty:
                    return [self._format_listing_record(r, default_type="AGGREGATOR_SUPPLIER", default_badge="Supplier Match") for _, r in recs.iterrows()]
            except Exception as e:
                print(f"Error in recommend_supplier_listings: {e}")

        # Fallback
        if self.catalog is not None:
            sample = self.catalog.head(top_k)
            return [self._format_listing_record(r, default_type="AGGREGATOR_SUPPLIER", default_badge="Verified Farm Supplier") for _, r in sample.iterrows()]
        return []

    def get_next_basket(self, customer_id: str, top_k: int = 6):
        """Model 4: Next-Basket Recommendation (NBR frequency baseline)"""
        c_str = str(customer_id)
        if not REC_ENGINE_AVAILABLE or self.purchase_data is None or self.catalog is None:
            return self._cold_start_popular(top_k, "NEXT_BASKET_COLD_START", "Next Pick")
        try:
            recs = predict_next_basket(self.purchase_data, self.catalog, c_str, top_n=top_k)
            if recs is not None and not recs.empty:
                return [self._format_listing_record(r, default_type="NEXT_BASKET", default_badge="Next Pick") for _, r in recs.iterrows()]
        except Exception as e:
            print(f"Error in predict_next_basket: {e}")
        return self._cold_start_popular(top_k, "NEXT_BASKET_COLD_START", "Next Pick")

    def get_recency_weighted(self, customer_id: str, top_k: int = 6):
        """Model 5: Recency-Weighted Recommendations (time-decay scoring)"""
        c_str = str(customer_id)
        if not REC_ENGINE_AVAILABLE or self.catalog is None:
            return self._cold_start_popular(top_k, "RECENCY_WEIGHTED_COLD_START", "Fresh Pick")
        try:
            pd_data = self.purchase_data if self.purchase_data is not None else pd.DataFrame()
            recs = recency_weighted_recommendations(pd_data, self.catalog, c_str, top_n=top_k)
            if recs is not None and not recs.empty:
                return [self._format_listing_record(r, default_type="RECENCY_WEIGHTED", default_badge="Recent Pick") for _, r in recs.iterrows()]
        except Exception as e:
            print(f"Error in recency_weighted_recommendations: {e}")
        return self._cold_start_popular(top_k, "RECENCY_WEIGHTED_COLD_START", "Fresh Pick")

    def get_price_aware(self, customer_id: str, top_k: int = 6):
        """Model 6: Price-Aware Recommendations (budget-fit + popularity heuristic)"""
        c_str = str(customer_id)
        if not REC_ENGINE_AVAILABLE or self.catalog is None:
            return self._cold_start_popular(top_k, "PRICE_AWARE_COLD_START", "Price Smart")
        try:
            pd_data = self.purchase_data if self.purchase_data is not None else pd.DataFrame()
            recs = price_aware_recommendations(pd_data, self.catalog, c_str, top_n=top_k)
            if recs is not None and not recs.empty:
                return [self._format_listing_record(r, default_type="PRICE_AWARE", default_badge="Price Smart") for _, r in recs.iterrows()]
        except Exception as e:
            print(f"Error in price_aware_recommendations: {e}")
        return self._cold_start_popular(top_k, "PRICE_AWARE_COLD_START", "Price Smart")

    def get_local_popularity(self, customer_id: str = None, top_k: int = 6, region_override: str = None):
        """Model 7: Local Popularity Recommendations (region-based trending)"""
        c_str = str(customer_id) if customer_id else "anonymous"
        if not REC_ENGINE_AVAILABLE or self.catalog is None:
            return self._cold_start_popular(top_k, "LOCAL_POPULARITY_COLD_START", "Local Trend")
        try:
            pd_data = self.purchase_data if self.purchase_data is not None else pd.DataFrame()
            tables = self.tables if self.tables else {}
            recs = local_popularity_recommendations(
                pd_data, self.catalog, c_str,
                tables=tables, top_n=top_k, region_override=region_override
            )
            if recs is not None and not recs.empty:
                return [self._format_listing_record(r, default_type="LOCAL_POPULARITY", default_badge="Local Trend") for _, r in recs.iterrows()]
        except Exception as e:
            print(f"Error in local_popularity_recommendations: {e}")
        return self._cold_start_popular(top_k, "LOCAL_POPULARITY_COLD_START", "Local Trend")

    def _cold_start_popular(self, top_k: int, rec_type: str = "POPULAR", badge: str = "Popular") -> list:
        """Cold-start fallback: return top-rated catalog items."""
        if self.catalog is not None and not self.catalog.empty:
            cat = self.catalog.copy()
            if "rating_avg" in cat.columns:
                cat = cat.sort_values("rating_avg", ascending=False)
            sample = cat.head(top_k)
            return [
                self._format_listing_record(
                    r,
                    default_type=rec_type,
                    default_badge=f"#{i+1} {badge}"
                )
                for i, (_, r) in enumerate(sample.iterrows())
            ]
        return []

    def get_discover_dashboard(self, customer_id: str):
        """
        Unified Discover Dashboard for Customers — Combines 4 extended recommendation models.
        Used for the 'Discover' tab in the customer-facing frontend.
        Supports cold-start for newly registered customers.
        """
        c_str = str(customer_id)
        is_new = self.is_new_customer(c_str)

        next_basket = self.get_next_basket(c_str, top_k=4)
        recency = self.get_recency_weighted(c_str, top_k=4)
        price_smart = self.get_price_aware(c_str, top_k=4)
        local_pop = self.get_local_popularity(c_str, top_k=4)

        # Log discover view to Supabase
        self._sync_event_to_supabase("user_interaction", {
            "customer_id": c_str,
            "interaction_type": "DISCOVER_VIEW",
            "interaction_weight": 1.0,
            "is_cold_start": is_new
        })

        return {
            "customer_id": c_str,
            "is_new_customer": is_new,
            "mode": "cold_start_popularity" if is_new else "personalized",
            "location": "Bengaluru & Mandya Corridor",
            "sections": {
                "next_basket": {
                    "model_name": "Next-Basket Prediction (NBR Frequency Baseline)",
                    "title": "🛍️ YOUR NEXT PICKS",
                    "subtitle": "Predicted for your next purchase based on your basket patterns" if not is_new else "Top picks for new members — start your first basket!",
                    "items": next_basket
                },
                "recency_weighted": {
                    "model_name": "Recency-Weighted (Time-Decay Scoring)",
                    "title": "⏱️ FRESH ON YOUR RADAR",
                    "subtitle": "Items you've bought recently, still available and fresh" if not is_new else "Freshest farm produce available right now",
                    "items": recency
                },
                "price_smart": {
                    "model_name": "Price-Aware (Budget-Fit + Popularity Heuristic)",
                    "title": "💰 PRICE-SMART PICKS",
                    "subtitle": "Matches your usual spending range" if not is_new else "Best value farm produce for budget-conscious buyers",
                    "items": price_smart
                },
                "local_popular": {
                    "model_name": "Local Popularity (Region-Based Trending)",
                    "title": "📍 POPULAR NEAR YOU",
                    "subtitle": "Trending in your local area — what your neighbours are buying",
                    "items": local_pop
                }
            }
        }

    def register_new_listing(self, listing_dict: dict):
        """Dynamically registers a newly published crop harvest listing into the active recommendation catalog."""
        if self.catalog is None:
            self.catalog = pd.DataFrame()
        new_df = pd.DataFrame([{
            "listing_id": str(listing_dict.get("id") or listing_dict.get("listing_id")),
            "crop_name": listing_dict.get("crop_name"),
            "farmer_name": listing_dict.get("farmer_name"),
            "title": listing_dict.get("title"),
            "price_per_unit": float(listing_dict.get("price_per_unit") or 30.0),
            "unit": listing_dict.get("unit") or "kg",
            "quantity": float(listing_dict.get("available_quantity") or 100.0),
            "is_organic": bool(listing_dict.get("is_organic", True)),
            "grade": listing_dict.get("grade") or "A",
            "rating_avg": float(listing_dict.get("rating_avg") or 5.0),
            "rating_count": int(listing_dict.get("rating_count") or 1),
            "status": "AVAILABLE"
        }])
        self.catalog = pd.concat([new_df, self.catalog], ignore_index=True)
        return {"status": "success", "listing_id": listing_dict.get("id")}

    def update_listing_stock(self, listing_id_or_crop: str, new_qty: float):
        """Sync live stock quantity changes from orders/cancellations into predictor.catalog."""
        if self.catalog is None or self.catalog.empty:
            return
        key = str(listing_id_or_crop).strip()
        mask = self.catalog["listing_id"].astype(str) == key
        if not mask.any() and "crop_name" in self.catalog.columns:
            mask = self.catalog["crop_name"].astype(str).str.lower() == key.lower()
        if mask.any():
            qty_val = max(0.0, float(new_qty))
            if "quantity" in self.catalog.columns:
                self.catalog.loc[mask, "quantity"] = qty_val
            if "available_quantity" in self.catalog.columns:
                self.catalog.loc[mask, "available_quantity"] = qty_val
            self.catalog.loc[mask, "status"] = "AVAILABLE" if qty_val > 0 else "OUT_OF_STOCK"

    def recommend_similar_listings(self, listing_id: str, top_k: int = 5):
        """Find similar listings (used by ml/api/main.py)"""
        return self.get_replacement_listings(listing_id, top_k=top_k)

    # Backward compatibility helper
    def recommend_for_customer(self, customer_id: str, top_k: int = 10):
        picked = self.get_picked_for_you(customer_id, top_k=top_k)
        if len(picked) < top_k:
            buy_again = self.get_buy_again(customer_id, top_k=top_k - len(picked))
            picked.extend(buy_again)
        return picked[:top_k]



if __name__ == "__main__":
    predictor = RecommendationPredictor()
    sample_cust = "415c5186-549e-44e9-9132-6d158175f5c1"
    dashboard = predictor.get_customer_home_dashboard(sample_cust)
    print("Sample Customer Home Dashboard output sections:", list(dashboard["sections"].keys()))

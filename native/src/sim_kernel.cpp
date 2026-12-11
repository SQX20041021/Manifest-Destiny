#include "gdext_bridge.hpp"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <new>
#include <numeric>
#include <vector>
#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace msim {

// Exact 15 Grand-Strategy Professions ordered to match Data.POP_TYPES:
// 0: academics, 1: aristocrats, 2: bureaucrats, 3: capitalists, 4: clergymen,
// 5: clerks, 6: engineers, 7: farmers, 8: laborers, 9: machinists,
// 10: officers, 11: peasants, 12: shopkeepers, 13: slaves, 14: soldiers
constexpr int NUM_PROFS = 15;
constexpr int NUM_IGS = 8;
// IG index order matching Data.GROUPS keys order passed from GDScript:
// 0: industrialists, 1: landowners, 2: intelligentsia, 3: trade_unions,
// 4: armed_forces, 5: devout, 6: rural_folk, 7: petty_bourgeoisie

struct ProfSpec {
    double qol_base;
    double wage_weight;
    double edu_target;
    double dep_ratio;
    double qual_gate;   // 0 = open, higher = requires literacy/education
    int tier;           // 0 = Lower, 1 = Middle, 2 = Upper
    int primary_ig;
    double primary_w;
    int secondary_ig;
    double secondary_w;
};

// Constants synchronized with 19th-century pop archetype baselines
constexpr ProfSpec PROF_SPECS[NUM_PROFS] = {
    /* 0  academics   */ {10.0, 4.0, 0.85, 0.50, 0.65, 1, 2, 0.85, 7, 0.15},
    /* 1  aristocrats */ {20.0, 5.0, 0.65, 0.00, 0.55, 2, 1, 0.90, 5, 0.10},
    /* 2  bureaucrats */ {10.0, 4.0, 0.55, 0.50, 0.45, 1, 2, 0.55, 7, 0.45},
    /* 3  capitalists */ {20.0, 5.0, 0.75, 0.00, 0.60, 2, 0, 0.92, 7, 0.08},
    /* 4  clergymen   */ {10.0, 3.0, 0.78, 0.50, 0.45, 1, 5, 0.88, 1, 0.12},
    /* 5  clerks      */ { 7.0, 1.5, 0.35, 0.50, 0.20, 0, 7, 0.50, 2, 0.50},
    /* 6  engineers   */ {10.0, 3.0, 0.80, 0.50, 0.55, 1, 0, 0.60, 7, 0.40},
    /* 7  farmers     */ {10.0, 2.0, 0.16, 0.50, 0.02, 0, 6, 0.82, 5, 0.18},
    /* 8  laborers    */ { 5.0, 1.0, 0.08, 0.50, 0.00, 0, 3, 0.75, 6, 0.25},
    /* 9  machinists  */ { 7.0, 1.5, 0.24, 0.50, 0.12, 0, 3, 0.85, 7, 0.15},
    /* 10 officers    */ {10.0, 5.0, 0.60, 0.50, 0.50, 1, 4, 0.88, 1, 0.12},
    /* 11 peasants    */ { 5.0, 0.2, 0.03, 0.25, 0.00, 0, 6, 0.72, 5, 0.28},
    /* 12 shopkeepers */ {10.0, 3.0, 0.32, 0.50, 0.22, 1, 7, 0.82, 0, 0.18},
    /* 13 slaves      */ { 1.0, 0.0, 0.00, 0.00, 0.00, 0, 6, 0.00, 6, 0.00},
    /* 14 soldiers    */ { 7.0, 1.5, 0.14, 0.50, 0.02, 0, 4, 0.90, 3, 0.10},
};

class NativeSimKernel {
public:
    GDExtensionObjectPtr gd_obj = nullptr;

    static int64_t ping() {
        return 20261114LL;
    }

    static void solve_market_and_gdp(const Dict &params, Dict &out) {
        const int n_goods = static_cast<int>(params.get_i64("n_goods", 0));
        const int n_reg = static_cast<int>(params.get_i64("n_regions", 0));
        const int n_bld = static_cast<int>(params.get_i64("n_bld", 0));
        const int n_iters = std::clamp(static_cast<int>(params.get_i64("n_iters", 16)), 4, 32);
        const double va_scale = params.get_f64("va_scale", 2.2);

        if (n_goods <= 0 || n_reg <= 0) {
            out.set_f64("total_gdp", 0.0);
            return;
        }

        PackedF64 base_prices_arr(params.get_cptr("base_prices"));
        PackedF64 pop_demands_arr(params.get_cptr("pop_demands"));
        PackedF64 prev_prices_arr(params.get_cptr("prev_prices"));
        PackedF64 stockpiles_arr(params.get_cptr("stockpiles"));
        PackedF64 base_sup_arr(params.get_cptr("base_supply"));
        PackedF64 exp_dem_arr(params.get_cptr("export_demand"));
        PackedF64 import_sup_arr(params.get_cptr("import_supply"));
        PackedF64 shortage_prev_arr(params.get_cptr("shortage_prev"));

        PackedI32 b_reg_arr(params.get_cptr("b_reg"));
        PackedF64 b_lvl_arr(params.get_cptr("b_lvl"));
        PackedF64 b_in_mult_arr(params.get_cptr("b_in_mult"));
        PackedF64 b_acc_arr(params.get_cptr("b_acc"));
        PackedF64 b_wage_arr(params.get_cptr("b_wage_rate"));

        PackedI32 out_off_arr(params.get_cptr("out_off"));
        PackedI32 out_good_arr(params.get_cptr("out_good"));
        PackedF64 out_amt_arr(params.get_cptr("out_amt"));

        PackedI32 in_off_arr(params.get_cptr("in_off"));
        PackedI32 in_good_arr(params.get_cptr("in_good"));
        PackedF64 in_amt_arr(params.get_cptr("in_amt"));

        PackedF64 sub_va_arr(params.get_cptr("subsistence_va"));
        PackedF64 civic_va_arr(params.get_cptr("civic_va"));

        const double *base_prices = base_prices_arr.cdata();
        const double *pop_demands = pop_demands_arr.cdata();
        const double *prev_prices = prev_prices_arr.cdata();
        const double *stockpiles = stockpiles_arr.cdata();
        const double *base_sup = base_sup_arr.cdata();
        const int64_t base_sup_len = base_sup_arr.size();
        const double *exp_dem = exp_dem_arr.cdata();
        const int64_t exp_dem_len = exp_dem_arr.size();
        const double *import_sup = import_sup_arr.cdata();
        const int imp_len = static_cast<int>(import_sup_arr.size());
        const double *shortage_prev = shortage_prev_arr.cdata();
        const int sprev_len = static_cast<int>(shortage_prev_arr.size());

        const int32_t *b_reg = b_reg_arr.cdata();
        const double *b_lvl = b_lvl_arr.cdata();
        const double *b_in_mult = b_in_mult_arr.cdata();
        const double *b_acc = b_acc_arr.cdata();
        const double *b_wage = b_wage_arr.cdata();

        const int32_t *out_off = out_off_arr.cdata();
        const int32_t *out_good = out_good_arr.cdata();
        const double *out_amt = out_amt_arr.cdata();

        const int32_t *in_off = in_off_arr.cdata();
        const int32_t *in_good = in_good_arr.cdata();
        const double *in_amt = in_amt_arr.cdata();

        const double *sub_va = sub_va_arr.cdata();
        const double *civic_va = civic_va_arr.cdata();

        if (!base_prices || !pop_demands) {
            out.set_f64("total_gdp", 0.0);
            return;
        }

        PackedF64 prices_out, supply_out, demand_out, shortage_out, shortage_sev_out, fulfill_out;
        PackedF64 b_eff_out, b_profit_out, b_shortage_out, reg_va_out, reg_gdp_out;
        prices_out.resize(n_goods);
        supply_out.resize(n_goods);
        demand_out.resize(n_goods);
        shortage_out.resize(n_goods);
        shortage_sev_out.resize(n_goods);
        fulfill_out.resize(n_goods);
        b_eff_out.resize(std::max(1, n_bld));
        b_profit_out.resize(std::max(1, n_bld));
        b_shortage_out.resize(std::max(1, n_bld));
        reg_va_out.resize(n_reg);
        reg_gdp_out.resize(n_reg);

        double *prices = prices_out.data();
        double *supply = supply_out.data();
        double *demand = demand_out.data();
        double *shortage = shortage_out.data();
        double *shortage_sev = shortage_sev_out.data();
        double *fulfill = fulfill_out.data();
        double *b_eff = b_eff_out.data();
        double *b_profit = b_profit_out.data();
        double *b_shortage = b_shortage_out.data();
        double *reg_va = reg_va_out.data();
        double *reg_gdp = reg_gdp_out.data();
        for (int g = 0; g < n_goods; ++g) {
            shortage_sev[g] = (shortage_prev && g < sprev_len) ? std::clamp(shortage_prev[g], 0.0, 1.0) : 0.0;
            fulfill[g] = 1.0;
        }

        for (int g = 0; g < n_goods; ++g) {
            const double bp = std::max(1.0, base_prices[g]);
            prices[g] = (prev_prices && g < prev_prices_arr.size() && prev_prices[g] > 0.1) ? prev_prices[g] : bp;
            supply[g] = 0.0;
            demand[g] = std::max(0.0, pop_demands[g]);
            shortage[g] = 1.0;
        }
        for (int b = 0; b < n_bld; ++b) {
            b_eff[b] = 1.0;
            b_profit[b] = 0.0;
        }
        std::fill_n(reg_va, n_reg, 0.0);

        const int64_t out_off_len = out_off_arr.size();
        const int64_t out_g_len = out_good_arr.size();
        const int64_t in_off_len = in_off_arr.size();
        const int64_t in_g_len = in_good_arr.size();

        std::vector<double> b_util(std::max(1, n_bld), 1.0);
        std::vector<double> b_in_val_tot(std::max(1, n_bld), 0.0);
        if (in_off && in_good && in_amt) {
            for (int b = 0; b < n_bld; ++b) {
                if (b + 1 >= in_off_len) break;
                double tot_v = 0.0;
                const int32_t i0 = in_off[b];
                const int32_t i1 = in_off[b + 1];
                for (int32_t k = i0; k < i1 && k < in_g_len; ++k) {
                    const int32_t gid = in_good[k];
                    if (gid >= 0 && gid < n_goods) {
                        tot_v += std::max(0.0, in_amt[k]) * std::max(1.0, base_prices[gid]);
                    }
                }
                b_in_val_tot[b] = tot_v;
            }
        }

        // Iterative I/O equilibrium passes
        for (int it = 0; it < n_iters; ++it) {
            for (int g = 0; g < n_goods; ++g) {
                supply[g] = (base_sup && g < base_sup_len) ? std::max(0.0, base_sup[g]) : 0.0;
                demand[g] = std::max(0.0, pop_demands[g]) + ((exp_dem && g < exp_dem_len) ? std::max(0.0, exp_dem[g]) : 0.0);
            }

            if (b_lvl && b_in_mult && b_acc && out_off && in_off) {
                for (int b = 0; b < n_bld; ++b) {
                    const double lv = std::max(0.0, b_lvl[b]);
                    if (lv <= 0.0) {
                        b_eff[b] = 0.0;
                        b_shortage[b] = 0.0;
                        continue;
                    }
                    double eff_short = 1.0;
                    double b_sev = 0.0;
                    if (b + 1 < in_off_len && in_good && in_amt) {
                        const int32_t i0 = in_off[b];
                        const int32_t i1 = in_off[b + 1];
                        const double tot_v = std::max(1.0, b_in_val_tot[b]);
                        double max_sev = 0.0;
                        double dom_sev = 0.0;
                        double w_sev = 0.0;
                        for (int32_t k = i0; k < i1 && k < in_g_len; ++k) {
                            const int32_t gid = in_good[k];
                            if (gid >= 0 && gid < n_goods) {
                                const double f_g = fulfill[gid];
                                const double phys_gap = std::clamp(1.0 - f_g, 0.0, 1.0);
                                const double live_short = (f_g <= 0.02) ? 1.0 : ((f_g < 0.72) ? std::clamp((0.72 - f_g) / 0.70, 0.0, 0.82) : 0.0);
                                const double s_g = (f_g <= 0.02) ? 1.0 : std::max(live_short, std::min(phys_gap * 1.25, shortage_sev[gid] * 0.85));
                                const double w_share = (std::max(0.0, in_amt[k]) * std::max(1.0, base_prices[gid])) / tot_v;
                                max_sev = std::max(max_sev, s_g);
                                w_sev += w_share * s_g;
                                if (w_share >= 0.25) {
                                    dom_sev = std::max(dom_sev, s_g);
                                }
                            }
                        }
                        b_sev = std::max(dom_sev, 0.15 * max_sev + 0.85 * w_sev);
                        if (b_sev > 0.01) {
                            eff_short = std::clamp(1.0 - b_sev, 0.0, 1.0);
                        }
                    }

                    // Endogenous capacity throttling for deeply unprofitable/oversupplied plants (after it 0 price discovery)
                    if (it >= 1 && b + 1 < out_off_len && out_good && out_amt) {
                        const int32_t o0 = out_off[b];
                        const int32_t o1 = out_off[b + 1];
                        if (o1 > o0) {
                            double est_out = 0.0;
                            for (int32_t k = o0; k < o1 && k < out_g_len; ++k) {
                                const int32_t gid = out_good[k];
                                if (gid >= 0 && gid < n_goods) {
                                    est_out += std::max(0.0, out_amt[k]) * prices[gid];
                                }
                            }
                            est_out *= std::clamp(b_acc[b], 0.0, 1.0);
                            double est_in = 0.0;
                            if (b + 1 < in_off_len && in_good && in_amt) {
                                const int32_t i0 = in_off[b];
                                const int32_t i1 = in_off[b + 1];
                                const double im_unit = std::max(0.1, b_in_mult[b]);
                                for (int32_t k = i0; k < i1 && k < in_g_len; ++k) {
                                    const int32_t gid = in_good[k];
                                    if (gid >= 0 && gid < n_goods) {
                                        est_in += std::max(0.0, in_amt[k]) * im_unit * prices[gid];
                                    }
                                }
                            }
                            const double est_wage = (b_wage && b < b_wage_arr.size()) ? std::max(0.0, b_wage[b]) : 0.0;
                            const double margin_r = est_out / std::max(1.0, est_in * 0.92 + est_wage * 0.35);
                            const double tgt_u = std::clamp(margin_r, 0.24, 1.0);
                            b_util[b] = b_util[b] * 0.55 + tgt_u * 0.45;
                        }
                    }

                    const double run_eff = eff_short * b_util[b];
                    b_eff[b] = run_eff;
                    b_shortage[b] = std::clamp(std::max(b_sev, 1.0 - eff_short), 0.0, 1.0);

                    if (b + 1 < in_off_len && in_good && in_amt) {
                        const int32_t i0 = in_off[b];
                        const int32_t i1 = in_off[b + 1];
                        const double dem_eff = std::max(0.35, run_eff);
                        const double im = std::max(0.1, b_in_mult[b]) * dem_eff;
                        for (int32_t k = i0; k < i1 && k < in_g_len; ++k) {
                            const int32_t gid = in_good[k];
                            if (gid >= 0 && gid < n_goods) {
                                demand[gid] += std::max(0.0, in_amt[k]) * im;
                            }
                        }
                    }

                    if (b + 1 < out_off_len && out_good && out_amt) {
                        const int32_t o0 = out_off[b];
                        const int32_t o1 = out_off[b + 1];
                        const double om = run_eff * std::clamp(b_acc[b], 0.0, 1.0);
                        for (int32_t k = o0; k < o1 && k < out_g_len; ++k) {
                            const int32_t gid = out_good[k];
                            if (gid >= 0 && gid < n_goods) {
                                supply[gid] += std::max(0.0, out_amt[k]) * om;
                            }
                        }
                    }
                }
            }

            double max_dp = 0.0;
            for (int g = 0; g < n_goods; ++g) {
                const double bp = std::max(1.0, base_prices[g]);
                const double sp_buf = (stockpiles && g < stockpiles_arr.size()) ? std::max(0.0, stockpiles[g]) * 0.08 : 0.0;
                const double imp_buf = (import_sup && g < imp_len) ? std::max(0.0, import_sup[g]) : 0.0;
                const double s_eff = supply[g] + sp_buf + imp_buf;
                const double d_val = demand[g];
                const double denom = std::max({s_eff, d_val, 1.0});
                const double mult = std::clamp(1.0 + 0.75 * (d_val - s_eff) / denom, 0.25, 1.75);
                const double tgt_p = bp * mult;
                const double next_p = prices[g] * 0.35 + tgt_p * 0.65;
                max_dp = std::max(max_dp, std::abs(next_p - prices[g]));
                prices[g] = next_p;
                if (d_val > s_eff * 1.10 && d_val > 1.0) {
                    const double ratio = s_eff / d_val;
                    shortage[g] = std::clamp((ratio - 0.05) * 1.12, 0.04, 1.0);
                } else {
                    shortage[g] = 1.0;
                }
                if (d_val > 1.0 && s_eff < d_val) {
                    const double raw_f = std::clamp(s_eff / d_val, 0.0, 1.0);
                    fulfill[g] = (s_eff <= 0.01) ? (fulfill[g] * 0.25) : (fulfill[g] * 0.40 + raw_f * 0.60);
                } else {
                    fulfill[g] = fulfill[g] * 0.40 + 0.60;
                }
            }
            if (it >= 8 && max_dp < 0.015) {
                break;
            }
        }

        // Update persisted weekly shortage severity (progressive intensification under chronic starvation)
        for (int g = 0; g < n_goods; ++g) {
            const double prev_s = (shortage_prev && g < sprev_len) ? std::clamp(shortage_prev[g], 0.0, 1.0) : 0.0;
            const double d_val = demand[g];
            const double imp_buf = (import_sup && g < imp_len) ? std::max(0.0, import_sup[g]) : 0.0;
            const double s_eff = supply[g] + ((stockpiles && g < stockpiles_arr.size()) ? std::max(0.0, stockpiles[g]) * 0.08 : 0.0) + imp_buf;
            if (d_val > 1.0 && s_eff < d_val * 0.72) {
                const double gap = std::clamp((d_val * 0.75 - s_eff) / d_val, 0.02, 0.75);
                shortage_sev[g] = std::clamp(prev_s + 0.06 + gap * 0.28, 0.0, 1.0);
            } else {
                shortage_sev[g] = std::max(0.0, prev_s - 0.14);
            }
        }

        // Exact Value-Added per building & per region (output_val - input_cost)
        double total_b_va = 0.0;
        double total_gross = 0.0;
        double total_inputs = 0.0;
        if (b_reg && b_lvl && b_in_mult && b_acc && out_off && in_off) {
            for (int b = 0; b < n_bld; ++b) {
                const double eff = b_eff[b];
                if (eff <= 0.0) continue;
                const double om = eff * std::clamp(b_acc[b], 0.0, 1.0);
                double gross_out = 0.0;
                if (b + 1 < out_off_len && out_good && out_amt) {
                    const int32_t o0 = out_off[b];
                    const int32_t o1 = out_off[b + 1];
                    for (int32_t k = o0; k < o1 && k < out_g_len; ++k) {
                        const int32_t gid = out_good[k];
                        if (gid >= 0 && gid < n_goods) {
                            gross_out += std::max(0.0, out_amt[k]) * om * prices[gid];
                        }
                    }
                }
                double in_cost = 0.0;
                if (b + 1 < in_off_len && in_good && in_amt) {
                    const int32_t i0 = in_off[b];
                    const int32_t i1 = in_off[b + 1];
                    const double im = std::max(0.1, b_in_mult[b]) * eff;
                    for (int32_t k = i0; k < i1 && k < in_g_len; ++k) {
                        const int32_t gid = in_good[k];
                        if (gid >= 0 && gid < n_goods) {
                            in_cost += std::max(0.0, in_amt[k]) * im * prices[gid];
                        }
                    }
                }
                const double wage = (b_wage && b < b_wage_arr.size()) ? std::max(0.0, b_wage[b]) * eff : 0.0;
                b_profit[b] = gross_out - in_cost - wage;
                const double b_va = std::max(0.0, gross_out - in_cost);
                const int32_t rid = b_reg[b];
                if (rid >= 0 && rid < n_reg) {
                    reg_va[rid] += b_va * va_scale;
                }
                total_b_va += b_va * va_scale;
                total_gross += gross_out * va_scale;
                total_inputs += in_cost * va_scale;
            }
        }

        double total_gdp = 0.0;
        double total_sub_va = 0.0;
        double total_civ_va = 0.0;
        for (int r = 0; r < n_reg; ++r) {
            const double sva = (sub_va && r < sub_va_arr.size()) ? std::max(0.0, sub_va[r]) : 0.0;
            const double cva = (civic_va && r < civic_va_arr.size()) ? std::max(0.0, civic_va[r]) : 0.0;
            const double wk_va = reg_va[r] + sva + cva;
            reg_va[r] = wk_va;
            reg_gdp[r] = wk_va * 52.0;
            total_gdp += reg_gdp[r];
            total_sub_va += sva * 52.0;
            total_civ_va += cva * 52.0;
        }

        out.set_packed_f64("prices", prices_out);
        out.set_packed_f64("supply", supply_out);
        out.set_packed_f64("demand", demand_out);
        out.set_packed_f64("shortage", shortage_out);
        out.set_packed_f64("shortage_sev", shortage_sev_out);
        out.set_packed_f64("fulfill", fulfill_out);
        out.set_packed_f64("b_eff", b_eff_out);
        out.set_packed_f64("b_profit", b_profit_out);
        out.set_packed_f64("b_shortage", b_shortage_out);
        out.set_packed_f64("reg_va", reg_va_out);
        out.set_packed_f64("reg_gdp", reg_gdp_out);
        out.set_f64("total_gdp", total_gdp);
        out.set_f64("building_gdp", total_b_va * 52.0);
        out.set_f64("subsistence_gdp", total_sub_va);
        out.set_f64("civic_gdp", total_civ_va);
        out.set_f64("gross_output_yr", total_gross * 52.0);
        out.set_f64("input_cost_yr", total_inputs * 52.0);
    }

    static void step_regions_pops(const Dict &params, Dict &out) {
        const int n_reg = static_cast<int>(params.get_i64("n_regions", 0));
        if (n_reg <= 0) {
            out.set_f64("nat_sol", 8.0);
            return;
        }

        PackedF64 pop_m_arr(params.get_cptr("pop_m"));
        PackedF64 arable_arr(params.get_cptr("arable"));
        PackedF64 slave_share_arr(params.get_cptr("slave_share"));
        PackedF64 reg_lit_arr(params.get_cptr("reg_lit"));
        PackedF64 reg_sol_arr(params.get_cptr("reg_sol"));
        PackedF64 reg_rad_arr(params.get_cptr("reg_rad"));
        PackedF64 reg_loy_arr(params.get_cptr("reg_loy"));
        PackedF64 reg_va_arr(params.get_cptr("reg_va"));
        PackedF64 job_slots_arr(params.get_cptr("job_slots"));
        PackedF64 strata_curr_arr(params.get_cptr("strata_curr"));
        PackedF64 ig_vote_mult_arr(params.get_cptr("ig_vote_mult"));
        PackedI32 inc_arr(params.get_cptr("incorporated"));

        const double *pop_m = pop_m_arr.cdata();
        const double *arable = arable_arr.cdata();
        const double *slave_sh = slave_share_arr.cdata();
        const double *reg_lit = reg_lit_arr.cdata();
        const double *reg_sol = reg_sol_arr.cdata();
        const double *reg_rad = reg_rad_arr.cdata();
        const double *reg_loy = reg_loy_arr.cdata();
        const double *reg_va = reg_va_arr.cdata();
        const double *job_slots = job_slots_arr.cdata();
        const double *strata_curr = strata_curr_arr.cdata();
        const double *ig_vote_mult = ig_vote_mult_arr.cdata();
        const int32_t *inc_ptr = inc_arr.cdata();

        const double tax_rate = std::clamp(params.get_f64("tax_rate", 0.12), 0.0, 0.55);
        const double div_tax_rate = std::clamp(params.get_f64("div_tax_rate", tax_rate * 0.72), 0.0, 0.60);
        const double basket_cost = std::clamp(params.get_f64("basket_cost", 1.0), 0.55, 2.20);
        const double edu_access = std::clamp(params.get_f64("edu_access", 0.25), 0.02, 1.0);
        const double health_access = std::clamp(params.get_f64("health_access", 0.10), 0.0, 1.0);
        const double welfare_mult = std::clamp(params.get_f64("welfare_mult", 0.0), 0.0, 1.0);
        const double labor_participation = std::clamp(params.get_f64("labor_participation", 0.48), 0.30, 0.75);
        const double gov_wage_bill = params.get_f64("gov_wage_bill", 0.0);
        const double mil_wage_bill = params.get_f64("military_wage_bill", 0.0);
        const double tech_prod_bonus = params.get_f64("tech_prod_bonus", 0.0);
        const double wage_mult = std::clamp(params.get_f64("wage_mult", 1.0), 0.6, 2.5);
        const double police_suppress = params.get_f64("police_suppress", 0.0);
        const double leg_norm = std::clamp(params.get_f64("legitimacy", 70.0) / 100.0, 0.0, 1.0);
        const int serfdom = static_cast<int>(params.get_i64("serfdom", 0));
        const int abolition = static_cast<int>(params.get_i64("abolition", 0));
        const int init_only = static_cast<int>(params.get_i64("init_only", 0));
        const double sub_self_ratio = std::clamp(params.get_f64("sub_self_ratio", 0.72), 0.25, 0.85);
        const double pop_tech_mult = std::clamp(params.get_f64("pop_tech_mult", 1.0), 0.40, 1.50);
        const int n_goods = static_cast<int>(params.get_i64("n_goods", 0));

        PackedF64 needs_mat_arr(params.get_cptr("needs_mat"));
        PackedF64 goods_eff_arr(params.get_cptr("goods_eff_prices"));
        PackedF64 goods_base_arr(params.get_cptr("goods_base"));
        PackedF64 reg_profit_arr(params.get_cptr("reg_profit"));
        PackedF64 reg_wage_arr(params.get_cptr("reg_wage_mult"));
        PackedF64 reg_acc_qual_arr(params.get_cptr("reg_acc_qual"));
        PackedF64 reg_acc_pol_arr(params.get_cptr("reg_acc_pol"));
        PackedF64 reg_acc_rad_arr(params.get_cptr("reg_acc_rad"));
        PackedF64 reg_relief_arr(params.get_cptr("reg_relief_points"));
        PackedF64 reg_hh_arr(params.get_cptr("reg_hh_tax_cut"));
        PackedF64 reg_edu_arr(params.get_cptr("reg_edu_bonus"));

        const double *needs_mat = needs_mat_arr.cdata();
        const double *goods_eff = goods_eff_arr.cdata();
        const double *goods_base = goods_base_arr.cdata();
        const double *reg_profit = reg_profit_arr.cdata();
        const double *reg_wage = reg_wage_arr.cdata();
        const double *reg_acc_qual = reg_acc_qual_arr.cdata();
        const double *reg_acc_pol = reg_acc_pol_arr.cdata();
        const double *reg_acc_rad = reg_acc_rad_arr.cdata();
        const double *reg_relief = reg_relief_arr.cdata();
        const double *reg_hh = reg_hh_arr.cdata();
        const double *reg_edu = reg_edu_arr.cdata();
        const bool has_needs = (n_goods > 0 && needs_mat && needs_mat_arr.size() >= 35 * n_goods && goods_eff && goods_eff_arr.size() >= n_goods && goods_base && goods_base_arr.size() >= n_goods);

        double band_cost_live[35] = {};
        double band_cost_base[35] = {};
        if (has_needs) {
            for (int b = 0; b < 35; ++b) {
                const int row = b * n_goods;
                double cl = 0.0, cb = 0.0;
                for (int g = 0; g < n_goods; ++g) {
                    const double w = needs_mat[row + g];
                    if (w > 0.0) {
                        cl += w * goods_eff[g];
                        cb += w * std::max(1.0, goods_base[g]);
                    }
                }
                band_cost_live[b] = std::max(1.0, cl);
                band_cost_base[b] = std::max(1.0, cb);
            }
        }

        PackedF64 pop_next_arr, strata_next_arr, lit_next_arr, sol_next_arr, rad_next_arr, loy_next_arr;
        PackedF64 qual_next_arr, sub_va_next_arr, civic_va_next_arr;
        PackedF64 prof_tot_arr, ig_power_arr, pop_demands_arr, strata_econ_arr, wage_income_arr;

        pop_next_arr.resize(n_reg);
        strata_next_arr.resize(n_reg * NUM_PROFS);
        lit_next_arr.resize(n_reg);
        sol_next_arr.resize(n_reg);
        rad_next_arr.resize(n_reg);
        loy_next_arr.resize(n_reg);
        qual_next_arr.resize(n_reg);
        sub_va_next_arr.resize(n_reg);
        civic_va_next_arr.resize(n_reg);
        prof_tot_arr.resize(NUM_PROFS);
        ig_power_arr.resize(NUM_IGS);
        pop_demands_arr.resize(std::max(1, n_goods));
        strata_econ_arr.resize(12); // 3 tiers x [pop_m, sum_income, sum_expense, sum_tax]
        wage_income_arr.resize(NUM_PROFS);

        double *pop_next = pop_next_arr.data();
        double *strata_next = strata_next_arr.data();
        double *lit_next = lit_next_arr.data();
        double *sol_next = sol_next_arr.data();
        double *rad_next = rad_next_arr.data();
        double *loy_next = loy_next_arr.data();
        double *qual_next = qual_next_arr.data();
        double *sub_va_next = sub_va_next_arr.data();
        double *civic_va_next = civic_va_next_arr.data();
        double *prof_tot = prof_tot_arr.data();
        double *ig_power = ig_power_arr.data();
        double *pop_demands = pop_demands_arr.data();
        double *strata_econ = strata_econ_arr.data();
        double *wage_income = wage_income_arr.data();

        std::fill_n(prof_tot, NUM_PROFS, 0.0);
        std::fill_n(ig_power, NUM_IGS, 0.0);
        std::fill_n(pop_demands, std::max(1, n_goods), 0.0);
        std::fill_n(strata_econ, 12, 0.0);
        std::fill_n(wage_income, NUM_PROFS, 0.0);

        double total_pop_m = 0.0;
        double sum_wf_m = 0.0;
        double sum_dep_m = 0.0;
        double sum_sol_w = 0.0;
        double sum_lit_w = 0.0;
        double sum_rad = 0.0;
        double sum_loy = 0.0;
        double sum_births = 0.0;
        double sum_deaths = 0.0;
        double sum_promo = 0.0;
        double sum_lit_delta = 0.0;
        double tier_sol_w[3] = {0.0, 0.0, 0.0};
        double tier_pop[3] = {0.0, 0.0, 0.0};

        const bool has_slots = (job_slots && job_slots_arr.size() >= n_reg * NUM_PROFS);
        const bool has_strata = (strata_curr && strata_curr_arr.size() >= n_reg * NUM_PROFS);
        const bool has_prev = has_strata && init_only == 0;

        // ── Pass 1: jobs are WORKER positions. Labor pool = pop x participation;
        //    assign workers to slots, then derive household pop via dep_ratio.
        //    Accumulate national real worker counts for bureaucrats/clerks/soldiers. ──
        std::vector<double> ctx_pm(n_reg), ctx_arab(n_reg), ctx_sol(n_reg), ctx_lit(n_reg);
        std::vector<double> ctx_rad(n_reg), ctx_loy(n_reg), ctx_edu(n_reg), ctx_pcapva(n_reg);
        std::vector<double> ctx_pmult(n_reg), ctx_wm(n_reg), ctx_peascap(n_reg);
        std::vector<double> ctx_pol(n_reg), ctx_radm(n_reg);
        std::vector<int> ctx_inc(n_reg);
        double nat_w25 = 0.0;
        double nat_w14 = 0.0;
        constexpr int FILL_ORDER[13] = {3, 1, 6, 0, 2, 10, 4, 12, 9, 5, 14, 7, 8};
        const double move_rate = (init_only != 0) ? 1.0 : (serfdom != 0 ? 0.045 : 0.11);

        for (int r = 0; r < n_reg; ++r) {
            const double pm = std::max(0.01, (pop_m && r < pop_m_arr.size()) ? pop_m[r] : 0.05);
            const double arab = (arable && r < arable_arr.size()) ? std::max(4.0, arable[r]) : 20.0;
            const double cur_lit = std::clamp((reg_lit && r < reg_lit_arr.size()) ? reg_lit[r] : 0.25, 0.02, 0.99);
            const double cur_sol = std::clamp((reg_sol && r < reg_sol_arr.size()) ? reg_sol[r] : 8.5, 1.0, 28.0);
            const double cur_rad = std::max(0.0, (reg_rad && r < reg_rad_arr.size()) ? reg_rad[r] : 0.0);
            const double cur_loy = std::max(0.0, (reg_loy && r < reg_loy_arr.size()) ? reg_loy[r] : 0.0);
            const double slv_target = (abolition != 0) ? 0.0 : std::clamp((slave_sh && r < slave_share_arr.size()) ? slave_sh[r] : 0.0, 0.0, 0.65);
            const double r_va = (reg_va && r < reg_va_arr.size()) ? std::max(0.0, reg_va[r]) : 0.0;
            const int is_inc = (inc_ptr && r < inc_arr.size()) ? inc_ptr[r] : 1;
            const double local_edu = std::clamp(edu_access + ((reg_edu && r < reg_edu_arr.size()) ? reg_edu[r] : 0.0), 0.06, 0.98);
            const double acc_qual = (reg_acc_qual && r < reg_acc_qual_arr.size()) ? std::clamp(reg_acc_qual[r], 0.35, 1.10) : 1.0;
            const double acc_pol = (reg_acc_pol && r < reg_acc_pol_arr.size()) ? std::clamp(reg_acc_pol[r], 0.08, 1.05) : 1.0;
            const double acc_rad = (reg_acc_rad && r < reg_acc_rad_arr.size()) ? std::clamp(reg_acc_rad[r], 0.75, 2.00) : 1.0;

            const double qual_idx = std::clamp(
                (0.15 + cur_lit * 0.55 + local_edu * 0.25 + (is_inc ? 0.08 : -0.10)) * acc_qual,
                0.08, 1.0
            );
            qual_next[r] = qual_idx;

            double target_s[NUM_PROFS] = {};
            target_s[13] = pm * slv_target;
            const double free_pool = std::max(0.002, pm - target_s[13]);
            const double labor_pool = free_pool * labor_participation;
            double assigned_w = 0.0;
            for (int k = 0; k < 13; ++k) {
                const int p = FILL_ORDER[k];
                const double req = (has_slots) ? std::max(0.0, job_slots[r * NUM_PROFS + p]) : 0.0;
                const double gate = PROF_SPECS[p].qual_gate;
                const double fill_mult = (gate <= 0.01) ? 1.0 : std::clamp(qual_idx / gate, 0.22, 1.0);
                const double want_w = std::min(req * fill_mult, std::max(0.0, labor_pool - assigned_w));
                target_s[p] = want_w / std::max(0.05, 1.0 - PROF_SPECS[p].dep_ratio);
                assigned_w += want_w;
            }
            const double rem_w = std::max(0.0, labor_pool - assigned_w);
            const double peas_w_cap = std::max(0.005, arab * (serfdom != 0 ? 0.062 : 0.048)) * 0.75;
            const double peas_w = std::min(rem_w, peas_w_cap);
            target_s[11] += peas_w / 0.75;
            target_s[8] += std::max(0.0, rem_w - peas_w) / 0.5;

            double sum_check = 0.0;
            for (int p = 0; p < NUM_PROFS; ++p) {
                const double prev_p = has_prev ? std::max(0.0, strata_curr[r * NUM_PROFS + p]) : target_s[p];
                double next_p = prev_p + (target_s[p] - prev_p) * move_rate;
                next_p = std::max(0.0, next_p);
                strata_next[r * NUM_PROFS + p] = next_p;
                sum_check += next_p;
            }
            const double norm_f = (sum_check > 1e-6) ? (pm / sum_check) : 1.0;
            for (int p = 0; p < NUM_PROFS; ++p) {
                const double cnt = strata_next[r * NUM_PROFS + p] * norm_f;
                strata_next[r * NUM_PROFS + p] = cnt;
                prof_tot[p] += cnt;
                if (has_prev && p != 11 && p != 13) {
                    const double prev_c = std::max(0.0, strata_curr[r * NUM_PROFS + p]);
                    if (cnt > prev_c) {
                        sum_promo += (cnt - prev_c);
                    }
                }
            }
            nat_w25 += strata_next[r * NUM_PROFS + 2] * 0.5 + strata_next[r * NUM_PROFS + 5] * 0.5;
            nat_w14 += strata_next[r * NUM_PROFS + 14] * 0.5;

            const double r_prof = (reg_profit && r < reg_profit_arr.size()) ? reg_profit[r] : (r_va * 0.25);
            ctx_pm[r] = pm; ctx_arab[r] = arab; ctx_sol[r] = cur_sol; ctx_lit[r] = cur_lit;
            ctx_rad[r] = cur_rad; ctx_loy[r] = cur_loy; ctx_inc[r] = is_inc;
            ctx_edu[r] = local_edu;
            ctx_pcapva[r] = r_va / pm;
            ctx_wm[r] = (reg_wage && r < reg_wage_arr.size()) ? std::clamp(reg_wage[r], 0.28, 2.6) : wage_mult;
            ctx_pmult[r] = std::clamp(0.76 + (r_prof / std::max(500.0, r_va + 500.0)) * 0.65, 0.28, 1.58);
            ctx_peascap[r] = peas_w_cap;
            ctx_pol[r] = acc_pol;
            ctx_radm[r] = acc_rad;
        }

        // National real-denominator wage rates: SoL points per worker (£/wk / workers / 1650).
        // Paid wage bill == requested bill exactly (no proxy denominators, no clamps).
        const double gov_per_w = (nat_w25 > 1e-9) ? (gov_wage_bill / nat_w25 / 1650.0) : 0.0;
        const double mil_per_w = (nat_w14 > 1e-9) ? (mil_wage_bill / nat_w14 / 1650.0) : 0.0;
        const double gov_paid = gov_per_w * nat_w25 * 1650.0;
        const double mil_paid = mil_per_w * nat_w14 * 1650.0;

        // ── Pass 2: employment / wages / income. work_frac = employed / workers
        //    for EVERY profession; withdrawn jobs stop paying wages. ──
        for (int r = 0; r < n_reg; ++r) {
            const double pm = ctx_pm[r];
            const double arab = ctx_arab[r];
            const double cur_sol = ctx_sol[r];
            const double cur_lit = ctx_lit[r];
            const double cur_rad = ctx_rad[r];
            const double cur_loy = ctx_loy[r];
            const int is_inc = ctx_inc[r];
            const double local_edu = ctx_edu[r];
            const double per_cap_va = ctx_pcapva[r];
            const double r_wm = ctx_wm[r];
            const double profit_mult = ctx_pmult[r];
            const double peas_w_cap = ctx_peascap[r];
            const double hh_cut = (reg_hh && r < reg_hh_arr.size()) ? reg_hh[r] : 0.0;
            const double relief_pts = (reg_relief && r < reg_relief_arr.size()) ? reg_relief[r] : 0.0;
            const double eff_tax = std::max(0.02, tax_rate - hh_cut);
            const double eff_div = std::max(0.02, div_tax_rate - hh_cut);

            double r_sol_w = 0.0;
            double r_lit_tgt_w = 0.0;

            for (int p = 0; p < NUM_PROFS; ++p) {
                const double cnt = strata_next[r * NUM_PROFS + p];
                const auto &sp = PROF_SPECS[p];
                const double dep_r = sp.dep_ratio;
                const double workers = cnt * (1.0 - dep_r);
                sum_wf_m += workers;
                sum_dep_m += cnt - workers;

                double work_frac = 1.0;
                if (p == 11) {
                    work_frac = (workers > 1e-9) ? std::clamp(peas_w_cap / std::max(workers, 1e-9), 0.0, 1.0) : 1.0;
                } else if (p != 13) {
                    const double employed = std::min(workers, has_slots ? std::max(0.0, job_slots[r * NUM_PROFS + p]) : 0.0);
                    work_frac = (workers > 1e-9) ? std::clamp(employed / std::max(workers, 1e-9), 0.0, 1.0) : 1.0;
                }

                const double wage_gain = sp.wage_weight * r_wm * (0.85 + 0.35 * tech_prod_bonus) * work_frac;
                const double va_sq = std::min(8.5, std::sqrt(std::max(0.0, per_cap_va)) * 0.026);
                double div_gain = 0.0;
                if (p == 1 || p == 3) {
                    div_gain = va_sq * 1.18 * profit_mult;
                } else if (p == 7 || p == 12) {
                    div_gain = va_sq * 0.56 * profit_mult;
                } else if (p != 11 && p != 13) {
                    div_gain = va_sq * 0.34 * (0.65 + 0.35 * profit_mult);
                }

                const int cur_band = std::clamp(static_cast<int>(std::round(cur_sol + (sp.tier - 0.5) * 3.5)) - 1, 0, 34);
                const double live_ratio = has_needs ? (band_cost_live[cur_band] / band_cost_base[cur_band]) : basket_cost;
                const double mkt_ratio = (p == 11) ? (sub_self_ratio + (1.0 - sub_self_ratio) * live_ratio) : live_ratio;

                const double tax_frac = (p == 13 || p == 11) ? (eff_tax * 0.42) : ((sp.tier == 2) ? eff_div : eff_tax);
                double welf_gain = welfare_mult * ((sp.tier == 0 && p != 13) ? 1.85 : ((sp.tier == 1) ? 0.45 : 0.0));
                if (p != 13) {
                    welf_gain += relief_pts;
                }
                // Government payroll & army wages spread over national real worker counts, scaled to per-pop (workers + dependents).
                double gov_wage_gain = 0.0;
                if (p == 2 || p == 5) {
                    gov_wage_gain = gov_per_w * (1.0 - dep_r);
                }
                if (p == 14) {
                    gov_wage_gain += mil_per_w * (1.0 - dep_r);
                }
                double gross_wealth = sp.qol_base * 0.72 + wage_gain * 1.15 + div_gain + welf_gain + gov_wage_gain;
                if (p == 13) {
                    gross_wealth = 2.8;
                } else if (p == 11) {
                    gross_wealth = 6.9 + std::min(2.2, va_sq * 0.58) + welfare_mult * 0.65 + relief_pts - (serfdom != 0 ? 0.65 : 0.0);
                }
                const double after_tax_wealth = gross_wealth * (1.0 - tax_frac * 0.45);
                const double real_pp = (p == 13) ? 2.8 : (after_tax_wealth / std::clamp(mkt_ratio, 0.55, 1.95) + health_access * 0.90);
                const double prof_sol = std::clamp(real_pp, 1.5, 32.0);

                r_sol_w += prof_sol * cnt;
                tier_sol_w[sp.tier] += prof_sol * cnt;
                tier_pop[sp.tier] += cnt;

                const double inc_wk = cnt * (gross_wealth * 1650.0);
                const double exp_wk = cnt * (cur_sol * 1450.0 * mkt_ratio);
                // Actual take rate is tax_frac*0.45 (see after_tax_wealth above); reporting the
                // full tax_frac would overstate strata tax burden ~2.2x in the UI panel.
                const double tax_wk = inc_wk * tax_frac * 0.45;
                wage_income[p] += cnt * (wage_gain * 1.15 + gov_wage_gain) * 1650.0;
                const int t4 = sp.tier * 4;
                strata_econ[t4 + 0] += cnt;
                strata_econ[t4 + 1] += inc_wk;
                strata_econ[t4 + 2] += exp_wk;
                strata_econ[t4 + 3] += tax_wk;

                if (has_needs && cnt > 1e-6) {
                    const int p_band = std::clamp(static_cast<int>(std::round(prof_sol)) - 1, 0, 34);
                    const double mult_p = (p == 11) ? (1.0 - sub_self_ratio) : ((p == 13) ? 0.32 : ((p == 8) ? (0.45 + 0.55 * work_frac) : 1.0));
                    const double c_mult = cnt * mult_p;
                    const int row_off = p_band * n_goods;
                    for (int g = 0; g < n_goods; ++g) {
                        pop_demands[g] += needs_mat[row_off + g] * c_mult;
                    }
                }

                const double p_edu = std::max(sp.edu_target * 0.75, std::min(0.98, 0.07 + sp.edu_target * 0.45 + local_edu * 0.92 + (is_inc ? 0.04 : -0.06)));
                r_lit_tgt_w += p_edu * cnt;

                if (p != 13) {
                    const double vote_share = (is_inc != 0) ? 1.0 : 0.25;
                    const double tier_p = (sp.tier == 2) ? 3.8 : ((sp.tier == 1) ? 1.85 : 0.55);
                    const double wealth_p = std::clamp(prof_sol / 8.0, 0.35, 3.2);
                    const double raw_pol = cnt * 1000.0 * vote_share * tier_p * wealth_p * ctx_pol[r];
                    const double ig_w0 = (ig_vote_mult && sp.primary_ig < ig_vote_mult_arr.size()) ? ig_vote_mult[sp.primary_ig] : 1.0;
                    const double ig_w1 = (ig_vote_mult && sp.secondary_ig < ig_vote_mult_arr.size()) ? ig_vote_mult[sp.secondary_ig] : 1.0;
                    ig_power[sp.primary_ig] += raw_pol * sp.primary_w * ig_w0;
                    ig_power[sp.secondary_ig] += raw_pol * sp.secondary_w * ig_w1;
                }
            }

            const double r_sol_tgt = r_sol_w / pm;
            const double r_lit_tgt = std::clamp(r_lit_tgt_w / pm, 0.04, 0.96);

            const double next_sol = (init_only != 0) ? std::clamp(cur_sol * 0.45 + r_sol_tgt * 0.55, 2.0, 32.0) : std::clamp(cur_sol + (r_sol_tgt - cur_sol) * 0.055, 2.0, 32.0);
            const double lit_k = (r_lit_tgt >= cur_lit) ? 0.0024 : 0.0004;
            const double next_lit = (init_only != 0) ? std::max(cur_lit, cur_lit * 0.7 + r_lit_tgt * 0.3) : std::clamp(cur_lit + (r_lit_tgt - cur_lit) * lit_k, 0.02, 0.98);
            sum_lit_delta += (next_lit - cur_lit) * pm;

            double next_pm = pm;
            // Birth/death telemetry accumulates on the init pass too (matches GD
            // fallback; reset() populates the society panel). Population growth
            // itself still only applies on non-init passes.
            const double birth_rate = std::clamp(0.00052 - (next_sol - 8.0) * 0.000018, 0.00024, 0.00076);
            const double mort_rate = std::clamp(0.00047 - (next_sol - 7.0) * 0.000015 - health_access * 0.00013, 0.00018, 0.00075) * pop_tech_mult;
            sum_births += pm * birth_rate;
            sum_deaths += pm * mort_rate;
            if (init_only == 0) {
                next_pm = std::max(0.01, pm * (1.0 + birth_rate - mort_rate));
            }

            const double expected_sol = 6.2 + next_lit * 4.8;
            const double sol_gap = expected_sol - next_sol;
            const double sol_drop = std::max(0.0, cur_sol - next_sol);
            const double sol_gain = std::max(0.0, next_sol - cur_sol);

            double next_rad = cur_rad;
            double next_loy = cur_loy;
            if (init_only == 0) {
                const double r_cap = pm * 550000.0;
                const double acc_r_m = ctx_radm[r];
                const double griev = pm * std::max(0.0, acc_r_m - 1.05) * 1100.0;
                const double rad_in = pm * (std::max(0.0, sol_gap) * 950.0 + sol_drop * 18000.0 + (tax_rate > 0.16 ? (tax_rate - 0.16) * 4500.0 : 0.0) + std::max(0.0, 0.45 - leg_norm) * 1400.0) * acc_r_m + griev;
                const double rad_out = pm * (std::max(0.0, -sol_gap) * 320.0 + police_suppress * 260.0 + health_access * 140.0) + cur_rad * 0.006;
                next_rad = std::clamp(cur_rad + rad_in - rad_out, 0.0, r_cap);

                const double loy_in = pm * (std::max(0.0, next_sol - expected_sol * 0.92) * 520.0 + sol_gain * 14000.0 + (leg_norm > 0.70 ? 280.0 : 0.0));
                const double loy_out = cur_loy * 0.007 + pm * sol_drop * 10000.0;
                next_loy = std::clamp(cur_loy + loy_in - loy_out, 0.0, r_cap);
            }

            const double p_cnt = strata_next[r * NUM_PROFS + 11];
            const double civic_cnt = strata_next[r * NUM_PROFS + 0] + strata_next[r * NUM_PROFS + 2] + strata_next[r * NUM_PROFS + 4] + strata_next[r * NUM_PROFS + 5] + strata_next[r * NUM_PROFS + 12];
            const double sva = p_cnt * 3400.0 * (0.85 + 0.15 * std::min(2.0, arab / 25.0)) * (is_inc ? 1.0 : 0.72);
            const double cva = civic_cnt * 7600.0 * (0.90 + 0.25 * tech_prod_bonus);

            pop_next[r] = next_pm;
            lit_next[r] = next_lit;
            sol_next[r] = next_sol;
            rad_next[r] = next_rad;
            loy_next[r] = next_loy;
            sub_va_next[r] = sva;
            civic_va_next[r] = cva;

            total_pop_m += next_pm;
            sum_sol_w += next_sol * next_pm;
            sum_lit_w += next_lit * next_pm;
            sum_rad += next_rad;
            sum_loy += next_loy;
        }

        const double denom_p = std::max(0.001, total_pop_m);
        out.set_packed_f64("pop_next", pop_next_arr);
        out.set_packed_f64("strata_next", strata_next_arr);
        out.set_packed_f64("lit_next", lit_next_arr);
        out.set_packed_f64("sol_next", sol_next_arr);
        out.set_packed_f64("rad_next", rad_next_arr);
        out.set_packed_f64("loy_next", loy_next_arr);
        out.set_packed_f64("qual_next", qual_next_arr);
        out.set_packed_f64("subsistence_va", sub_va_next_arr);
        out.set_packed_f64("civic_va", civic_va_next_arr);
        out.set_packed_f64("prof_totals", prof_tot_arr);
        out.set_packed_f64("ig_power", ig_power_arr);
        out.set_packed_f64("pop_demands", pop_demands_arr);
        out.set_packed_f64("strata_econ", strata_econ_arr);
        out.set_packed_f64("wage_income_by_strata", wage_income_arr);
        out.set_f64("gov_wage_paid", gov_paid);
        out.set_f64("mil_wage_paid", mil_paid);

        out.set_f64("total_pop_m", total_pop_m);
        out.set_f64("workforce_m", sum_wf_m);
        out.set_f64("dependents_m", sum_dep_m);
        out.set_f64("nat_sol", sum_sol_w / denom_p);
        out.set_f64("nat_lit", (sum_lit_w / denom_p) * 100.0);
        out.set_f64("sol_lower", tier_pop[0] > 1e-5 ? (tier_sol_w[0] / tier_pop[0]) : 6.0);
        out.set_f64("sol_middle", tier_pop[1] > 1e-5 ? (tier_sol_w[1] / tier_pop[1]) : 11.0);
        out.set_f64("sol_upper", tier_pop[2] > 1e-5 ? (tier_sol_w[2] / tier_pop[2]) : 17.0);
        out.set_f64("radicals_total", sum_rad);
        out.set_f64("loyalists_total", sum_loy);
        out.set_f64("births_wk", sum_births);
        out.set_f64("deaths_wk", sum_deaths);
        out.set_f64("promo_wk", sum_promo);
        out.set_f64("lit_delta_wk", sum_lit_delta / denom_p);
    }

    static void step_ai_countries(const Dict &params, Dict &out) {
        const int n = static_cast<int>(params.get_i64("n", 0));
        if (n <= 0) {
            return;
        }
        PackedF64 pop_in(params.get_cptr("pop_m"));
        PackedF64 bld_in(params.get_cptr("blds"));
        PackedF64 tech_in(params.get_cptr("tech_tier"));
        PackedF64 treas_in(params.get_cptr("treasury"));
        PackedF64 sol_in(params.get_cptr("sol"));
        PackedF64 lit_in(params.get_cptr("lit"));
        PackedI32 flags_in(params.get_cptr("flags"));  // bit 0: recognized, bit 1: decentralized, bit 2: coastal
        PackedF64 pg_in(params.get_cptr("pop_growth_wk"));
        PackedF64 pmul_in(params.get_cptr("prod_mult"));

        const double *pop = pop_in.cdata();
        const double *bld = bld_in.cdata();
        const double *tier = tech_in.cdata();
        const double *trs = treas_in.cdata();
        const double *sol = sol_in.cdata();
        const double *lit = lit_in.cdata();
        const int32_t *flg = flags_in.cdata();
        const double *pg_arr = pg_in.cdata();
        const int64_t pg_len = pg_in.size();
        const double *pmul_arr = pmul_in.cdata();
        const int64_t pmul_len = pmul_in.size();
        if (!pop || !bld || !tier || !trs || !sol || !lit || !flg) {
            return;
        }

        PackedF64 pop_out, trs_out, sol_out, lit_out, gdp_out, pres_out;
        pop_out.resize(n);
        trs_out.resize(n);
        sol_out.resize(n);
        lit_out.resize(n);
        gdp_out.resize(n);
        pres_out.resize(n);

        double *p_o = pop_out.data();
        double *t_o = trs_out.data();
        double *s_o = sol_out.data();
        double *l_o = lit_out.data();
        double *g_o = gdp_out.data();
        double *pr_o = pres_out.data();

        auto run_chunk = [&](int lo, int hi) {
            for (int i = lo; i < hi; ++i) {
                const double pm = std::max(0.01, pop[i]);
                const double bcnt = std::max(0.0, bld[i]);
                const int tt = std::clamp(static_cast<int>(tier[i]), 1, 5);
                const bool is_rec = (flg[i] & 1) != 0;
                const bool is_dec = (flg[i] & 2) != 0;
                const double pg_wk = (pg_arr && i < pg_len) ? pg_arr[i] : (is_dec ? 0.000048 : (0.00014 + (5 - tt) * 0.00002));
                const double pmul = (pmul_arr && i < pmul_len) ? std::clamp(pmul_arr[i], 0.5, 6.0) : 1.0;

                const double base_teff = 1.45 - 0.16 * (tt - 1);
                const double teff = base_teff * pmul;
                // Building VA + subsistence VA in £ Millions
                const double b_gdp_m = bcnt * 0.072 * teff * (is_dec ? 0.55 : 1.0);
                const double s_gdp_m = pm * (is_dec ? 0.18 : (0.24 * base_teff * (0.65 + 0.35 * pmul)));
                const double gdp_m = std::max(0.05, b_gdp_m + s_gdp_m);

                // Balanced weekly budget proportional to economy size
                const double wk_gdp = gdp_m * 1e6 / 52.0;
                const double tax = wk_gdp * (is_dec ? 0.055 : 0.108);
                const double exp = wk_gdp * (is_dec ? 0.054 : 0.104) + 60.0;
                const double trs_next = std::max(-gdp_m * 200000.0, trs[i] + (tax - exp));

                const double cal_scale = is_dec ? 0.45 : (is_rec ? 0.38 : 0.72);
                const double gdp_pc = (gdp_m * cal_scale) / pm;
                const double sol_tgt = std::clamp(is_dec ? 4.2 : (4.2 + std::sqrt(std::max(0.05, gdp_pc)) * 4.8 + (is_rec ? 0.6 : 0.0) + std::max(0.0, static_cast<double>(4 - tt)) * 0.55), 3.5, 22.0);
                const double sol_next = std::clamp(sol[i] + (sol_tgt - sol[i]) * 0.0045, 1.0, 26.0);

                const double lit_tgt = std::clamp(is_dec ? 0.06 : (0.10 + (5 - tt) * 0.13 + (is_rec ? 0.08 : 0.0) + std::min(0.28, std::max(0.0, pmul - 1.0) * 0.18)), 0.03, 0.94);
                const double lit_k = (lit_tgt >= lit[i]) ? 0.00055 : 0.00008;
                const double lit_next = std::clamp(lit[i] + (lit_tgt - lit[i]) * lit_k, 0.02, 0.96);

                const double next_pm = pm * (1.0 + pg_wk);

                const double prest = is_dec ? 3.0 : std::max(6.0, gdp_m * 0.65 + std::sqrt(next_pm) * 4.5 + (is_rec ? 18.0 : 5.0));

                p_o[i] = next_pm;
                t_o[i] = trs_next;
                s_o[i] = sol_next;
                l_o[i] = lit_next;
                g_o[i] = gdp_m;
                pr_o[i] = prest;
            }
        };

#ifdef _WIN32
        SYSTEM_INFO si{};
        GetSystemInfo(&si);
        const int n_threads = (n >= 128) ? static_cast<int>(std::min<DWORD>(4u, std::max<DWORD>(1u, si.dwNumberOfProcessors))) : 1;
        if (n_threads <= 1) {
            run_chunk(0, n);
        } else {
            struct ChunkTask {
                decltype(&run_chunk) fn;
                int lo;
                int hi;
            };
            auto entry = [](LPVOID lp) -> DWORD {
                auto *t = static_cast<ChunkTask *>(lp);
                (*t->fn)(t->lo, t->hi);
                return 0;
            };
            std::vector<ChunkTask> tasks;
            std::vector<HANDLE> handles;
            tasks.reserve(static_cast<size_t>(n_threads));
            handles.reserve(static_cast<size_t>(n_threads - 1));
            const int chunk = (n + n_threads - 1) / n_threads;
            for (int t = 1; t < n_threads; ++t) {
                const int lo = t * chunk;
                const int hi = std::min(n, lo + chunk);
                if (lo < hi) {
                    tasks.push_back(ChunkTask{&run_chunk, lo, hi});
                    HANDLE h = CreateThread(nullptr, 0, entry, &tasks.back(), 0, nullptr);
                    if (h) {
                        handles.push_back(h);
                    } else {
                        run_chunk(lo, hi);
                    }
                }
            }
            run_chunk(0, std::min(n, chunk));
            if (!handles.empty()) {
                WaitForMultipleObjects(static_cast<DWORD>(handles.size()), handles.data(), TRUE, INFINITE);
                for (HANDLE h : handles) {
                    CloseHandle(h);
                }
            }
        }
#else
        run_chunk(0, n);
#endif

        out.set_packed_f64("pop_m", pop_out);
        out.set_packed_f64("treasury", trs_out);
        out.set_packed_f64("sol", sol_out);
        out.set_packed_f64("lit", lit_out);
        out.set_packed_f64("gdp_m", gdp_out);
        out.set_packed_f64("prestige", pres_out);
    }

    static void compute_world_prestige_ranks(const Dict &params, Dict &out) {
        const int n = static_cast<int>(params.get_i64("n_countries", 0));
        const int m = static_cast<int>(params.get_i64("n_goods", 0));
        const int player_idx = static_cast<int>(params.get_i64("player_idx", -1));
        const double player_pres_mult = params.get_f64("player_pres_mult", 1.0);
        if (n <= 0) {
            return;
        }

        PackedF64 gmat_in(params.get_cptr("good_prod_mat"));
        PackedI32 gadv_in(params.get_cptr("good_is_adv"));
        PackedF64 bscales_in(params.get_cptr("bscales"));
        PackedF64 gdps_in(params.get_cptr("gdps"));
        PackedF64 own_mils_in(params.get_cptr("own_mils"));
        PackedI32 sub_idx_in(params.get_cptr("sub_of_idx"));
        PackedF64 base_pts_in(params.get_cptr("base_non_prod_pts"));
        PackedI32 is_rec_in(params.get_cptr("is_rec"));

        const double *gmat = gmat_in.cdata();
        const int32_t *gadv = gadv_in.cdata();
        const double *bscales = bscales_in.cdata();
        const double *gdps = gdps_in.cdata();
        const double *own_mils = own_mils_in.cdata();
        const int32_t *sub_idx = sub_idx_in.cdata();
        const double *base_pts = base_pts_in.cdata();
        const int32_t *is_rec = is_rec_in.cdata();
        if (!bscales || !gdps || !own_mils || !sub_idx || !base_pts || !is_rec) {
            return;
        }

        PackedF64 prod_pts_out, sub_gdp_out, sub_mil_out, prestige_out, p_top_pts;
        PackedI32 rank_order_out, p_top_gidx, p_top_grank;
        prod_pts_out.resize(n);
        sub_gdp_out.resize(n);
        sub_mil_out.resize(n);
        prestige_out.resize(n);
        rank_order_out.resize(n);

        double *prod_pts = prod_pts_out.data();
        double *sub_gdp = sub_gdp_out.data();
        double *sub_mil = sub_mil_out.data();
        double *prestige = prestige_out.data();
        int32_t *rank_order = rank_order_out.data();
        std::fill_n(prod_pts, n, 0.0);
        std::fill_n(sub_gdp, n, 0.0);
        std::fill_n(sub_mil, n, 0.0);

        std::vector<int32_t> top_gidx_vec;
        std::vector<int32_t> top_grank_vec;
        std::vector<double> top_pts_vec;

        if (m > 0 && gmat && gadv && gmat_in.size() >= static_cast<int64_t>(n) * m && gadv_in.size() >= m) {
            constexpr double BASE_RANK_PTS[3] = {20.0, 12.0, 6.0};
            for (int g = 0; g < m; ++g) {
                int c0 = -1, c1 = -1, c2 = -1;
                double v0 = 0.0, v1 = 0.0, v2 = 0.0;
                for (int i = 0; i < n; ++i) {
                    const double raw_v = gmat[i * m + g];
                    if (raw_v > 0.0) {
                        const double v = raw_v * bscales[i];
                        if (v > v0) {
                            c2 = c1; v2 = v1;
                            c1 = c0; v1 = v0;
                            c0 = i;  v0 = v;
                        } else if (v > v1) {
                            c2 = c1; v2 = v1;
                            c1 = i;  v1 = v;
                        } else if (v > v2) {
                            c2 = i;  v2 = v;
                        }
                    }
                }
                if (c0 < 0) continue;
                const double g_mult = (gadv[g] != 0) ? 1.35 : 0.70;
                const int wins[3] = {c0, c1, c2};
                const double wv[3] = {v0, v1, v2};
                for (int rk = 0; rk < 3; ++rk) {
                    const int wi = wins[rk];
                    if (wi < 0 || wv[rk] <= 0.0) break;
                    const double pts = BASE_RANK_PTS[rk] * g_mult;
                    prod_pts[wi] += pts;
                    if (wi == player_idx) {
                        top_gidx_vec.push_back(g);
                        top_grank_vec.push_back(rk + 1);
                        top_pts_vec.push_back(pts);
                    }
                }
            }
        }

        for (int i = 0; i < n; ++i) {
            const int ov = sub_idx[i];
            if (ov >= 0 && ov < n) {
                sub_gdp[ov] += gdps[i] * 0.50;
                sub_mil[ov] += own_mils[i] * 0.25;
            }
        }

        for (int i = 0; i < n; ++i) {
            const double gdp_pts = (gdps[i] + sub_gdp[i]) * 5.0;
            const double mil_pts = own_mils[i] + sub_mil[i];
            const double sub_factor = (sub_idx[i] >= 0) ? 0.50 : 1.0;
            const double rec_factor = (is_rec[i] != 0) ? 1.0 : 0.90;
            double tot = std::max(5.0, (gdp_pts + mil_pts + prod_pts[i] + base_pts[i]) * sub_factor * rec_factor);
            if (i == player_idx) {
                tot = std::max(5.0, tot * player_pres_mult);
            }
            prestige[i] = tot;
            rank_order[i] = i;
        }

        std::stable_sort(rank_order, rank_order + n, [&](int32_t a, int32_t b) {
            return prestige[a] > prestige[b];
        });

        const int tg_n = static_cast<int>(top_gidx_vec.size());
        p_top_gidx.resize(tg_n);
        p_top_grank.resize(tg_n);
        p_top_pts.resize(tg_n);
        int32_t *tg_p = p_top_gidx.data();
        int32_t *tr_p = p_top_grank.data();
        double *tp_p = p_top_pts.data();
        for (int k = 0; k < tg_n; ++k) {
            tg_p[k] = top_gidx_vec[k];
            tr_p[k] = top_grank_vec[k];
            tp_p[k] = top_pts_vec[k];
        }

        out.set_packed_f64("prestige_out", prestige_out);
        out.set_packed_f64("prod_pts_out", prod_pts_out);
        out.set_packed_f64("sub_gdp_out", sub_gdp_out);
        out.set_packed_f64("sub_mil_out", sub_mil_out);
        out.set_packed_i32("rank_order", rank_order_out);
        out.set_packed_i32("player_top_good_idx", p_top_gidx);
        out.set_packed_i32("player_top_good_rank", p_top_grank);
        out.set_packed_f64("player_top_good_pts", p_top_pts);
    }

    static int64_t hit_test_region_batch(const Dict &params) {
        const float px = static_cast<float>(params.get_f64("px", 0.0));
        const float py = static_cast<float>(params.get_f64("py", 0.0));
        const int n_polys = static_cast<int>(params.get_i64("n_polys", 0));
        if (n_polys <= 0) return -1;

        PackedV2 pts_arr(params.get_cptr("pts"));
        PackedI32 ring_off_arr(params.get_cptr("ring_off"));
        PackedI32 poly_reg_arr(params.get_cptr("poly_reg"));
        PackedF64 bbox_arr(params.get_cptr("bbox"));
        PackedV2 hole_pts_arr(params.get_cptr("hole_pts"));
        PackedI32 hole_ring_off_arr(params.get_cptr("hole_ring_off"));
        PackedI32 hole_poly_off_arr(params.get_cptr("hole_poly_off"));

        const Vector2f *pts = pts_arr.cdata();
        const int32_t *roff = ring_off_arr.cdata();
        const int32_t *preg = poly_reg_arr.cdata();
        const double *bbox = bbox_arr.cdata();
        const Vector2f *hpts = hole_pts_arr.cdata();
        const int32_t *hroff = hole_ring_off_arr.cdata();
        const int32_t *hpoff = hole_poly_off_arr.cdata();
        const int64_t pt_cnt = pts_arr.size();
        const int64_t hpt_cnt = hole_pts_arr.size();
        const bool has_holes = (hpts && hroff && hpoff && hole_poly_off_arr.size() >= n_polys + 1);

        if (!pts || !roff || !preg || !bbox || ring_off_arr.size() < n_polys + 1 || poly_reg_arr.size() < n_polys || bbox_arr.size() < n_polys * 4) {
            return -1;
        }

        auto pip = [](const Vector2f *arr, int32_t a, int32_t b, float x, float y) -> bool {
            bool inside = false;
            int32_t j = b - 1;
            for (int32_t i = a; i < b; j = i++) {
                const float xi = arr[i].x, yi = arr[i].y;
                const float xj = arr[j].x, yj = arr[j].y;
                if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / ((yj - yi) + 1e-12f) + xi)) {
                    inside = !inside;
                }
            }
            return inside;
        };

        for (int p = 0; p < n_polys; ++p) {
            const int b4 = p * 4;
            if (px < bbox[b4] || px > bbox[b4 + 2] || py < bbox[b4 + 1] || py > bbox[b4 + 3]) {
                continue;
            }
            const int32_t a = roff[p];
            const int32_t b = roff[p + 1];
            if (a < 0 || b <= a + 2 || b > pt_cnt) continue;
            if (!pip(pts, a, b, px, py)) continue;

            if (has_holes) {
                const int32_t hr0 = hpoff[p];
                const int32_t hr1 = hpoff[p + 1];
                bool in_hole = false;
                for (int32_t hr = hr0; hr < hr1 && hr + 1 < hole_ring_off_arr.size(); ++hr) {
                    const int32_t ha = hroff[hr];
                    const int32_t hb = hroff[hr + 1];
                    if (ha >= 0 && hb > ha + 2 && hb <= hpt_cnt && pip(hpts, ha, hb, px, py)) {
                        in_hole = true;
                        break;
                    }
                }
                if (in_hole) continue;
            }
            return preg[p];
        }
        return -1;
    }

    static void transform_packed_points(GDExtensionConstVariantPtr v_pts, GDExtensionConstVariantPtr v_off, GDExtensionConstVariantPtr v_scale, GDExtensionVariantPtr r_ret) {
        PackedV2 src(v_pts);
        Vector2f off{0.0f, 0.0f}, scl{1.0f, 1.0f};
        if (v_off && g_api.variant_get_type(v_off) == GDEXTENSION_VARIANT_TYPE_VECTOR2 && g_api.var_to_vec2) {
            g_api.var_to_vec2(&off, const_cast<GDExtensionVariantPtr>(v_off));
        }
        if (v_scale && g_api.variant_get_type(v_scale) == GDEXTENSION_VARIANT_TYPE_VECTOR2 && g_api.var_to_vec2) {
            g_api.var_to_vec2(&scl, const_cast<GDExtensionVariantPtr>(v_scale));
        }
        const int64_t n = src.size();
        PackedV2 dst;
        dst.resize(n);
        const Vector2f *sp = src.cdata();
        Vector2f *dp = dst.data();
        if (sp && dp) {
            for (int64_t i = 0; i < n; ++i) {
                dp[i].x = off.x + sp[i].x * scl.x;
                dp[i].y = off.y + sp[i].y * scl.y;
            }
        }
        dst.move_into_variant(r_ret);
    }
};

// ClassDB lifecycle & method dispatch trampolines
static GDExtensionObjectPtr create_kernel(void *, GDExtensionBool p_notify_postinitialize) {
    StringName parent_sn("RefCounted");
    StringName self_sn("NativeSimKernel");
    GDExtensionObjectPtr obj = g_api.classdb_construct_object2(parent_sn.ptr());
    auto *inst = new NativeSimKernel();
    inst->gd_obj = obj;
    g_api.object_set_instance(obj, self_sn.ptr(), inst);
    if (p_notify_postinitialize && g_api.mb_obj_notification && g_api.object_method_bind_ptrcall) {
        int64_t what = 0; // Object::NOTIFICATION_POSTINITIALIZE
        uint8_t reversed = 0;
        const void *args[2] = {&what, &reversed};
        g_api.object_method_bind_ptrcall(g_api.mb_obj_notification, obj, args, nullptr);
    }
    return obj;
}

static void free_kernel(void *, GDExtensionClassInstancePtr p_instance) {
    delete static_cast<NativeSimKernel *>(p_instance);
}

static void call_ping(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    int64_t v = NativeSimKernel::ping();
    g_api.variant_destroy(r_ret);
    g_api.var_from_int(r_ret, &v);
}

static void call_solve_market_and_gdp(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 1 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    Dict params(p_args[0]);
    Dict out;
    NativeSimKernel::solve_market_and_gdp(params, out);
    out.move_into_variant(r_ret);
}

static void call_step_regions_pops(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 1 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    Dict params(p_args[0]);
    Dict out;
    NativeSimKernel::step_regions_pops(params, out);
    out.move_into_variant(r_ret);
}

static void call_step_ai_countries(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 1 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    Dict params(p_args[0]);
    Dict out;
    NativeSimKernel::step_ai_countries(params, out);
    out.move_into_variant(r_ret);
}

static void call_compute_world_prestige_ranks(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 1 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    Dict params(p_args[0]);
    Dict out;
    NativeSimKernel::compute_world_prestige_ranks(params, out);
    out.move_into_variant(r_ret);
}

static void call_hit_test_region_batch(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 1 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    Dict params(p_args[0]);
    int64_t hit = NativeSimKernel::hit_test_region_batch(params);
    g_api.variant_destroy(r_ret);
    g_api.var_from_int(r_ret, &hit);
}

static void call_transform_packed_points(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *p_args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError *r_err) {
    if (argc < 3 || !p_args) {
        if (r_err) r_err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        return;
    }
    if (r_err) r_err->error = GDEXTENSION_CALL_OK;
    NativeSimKernel::transform_packed_points(p_args[0], p_args[1], p_args[2], r_ret);
}

static GDExtensionPropertyInfo make_prop(GDExtensionVariantType t, StringName &name, StringName &empty_cls, GdString &empty_hint) {
    GDExtensionPropertyInfo info{};
    info.type = t;
    info.name = name.mptr();
    info.class_name = empty_cls.mptr();
    info.hint = 0;
    info.hint_string = empty_hint.mptr();
    info.usage = 6; // PROPERTY_USAGE_DEFAULT
    return info;
}

static void register_classes() {
    StringName class_sn("NativeSimKernel");
    StringName parent_sn("RefCounted");
    StringName empty_sn("");
    GdString empty_hint("");

    GDExtensionClassCreationInfo5 cinfo{};
    cinfo.is_exposed = 1;
    cinfo.is_runtime = 0;
    cinfo.create_instance_func = &create_kernel;
    cinfo.free_instance_func = &free_kernel;
    g_api.classdb_register_class5(g_api.library, class_sn.ptr(), parent_sn.ptr(), &cinfo);

    auto reg_fn = [&](const char *mname, GDExtensionClassMethodCall fn, GDExtensionVariantType ret_type, const std::vector<std::pair<GDExtensionVariantType, const char *>> &args) {
        StringName m_sn(mname);
        StringName ret_name("");
        GDExtensionPropertyInfo ret_info = make_prop(ret_type, ret_name, empty_sn, empty_hint);
        std::vector<StringName *> arg_sns;
        std::vector<GDExtensionPropertyInfo> arg_infos;
        std::vector<GDExtensionClassMethodArgumentMetadata> arg_meta(args.size(), GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE);
        for (const auto &a : args) {
            auto *sn = new StringName(a.second);
            arg_sns.push_back(sn);
            arg_infos.push_back(make_prop(a.first, *sn, empty_sn, empty_hint));
        }

        GDExtensionClassMethodInfo minfo{};
        minfo.name = m_sn.mptr();
        minfo.call_func = fn;
        minfo.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL;
        minfo.has_return_value = (ret_type != GDEXTENSION_VARIANT_TYPE_NIL) ? 1 : 0;
        minfo.return_value_info = &ret_info;
        minfo.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
        minfo.argument_count = static_cast<uint32_t>(args.size());
        minfo.arguments_info = arg_infos.empty() ? nullptr : arg_infos.data();
        minfo.arguments_metadata = arg_meta.empty() ? nullptr : arg_meta.data();
        g_api.classdb_register_method(g_api.library, class_sn.ptr(), &minfo);

        for (auto *sn : arg_sns) delete sn;
    };

    reg_fn("ping", &call_ping, GDEXTENSION_VARIANT_TYPE_INT, {});
    reg_fn("solve_market_and_gdp", &call_solve_market_and_gdp, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {{GDEXTENSION_VARIANT_TYPE_DICTIONARY, "params"}});
    reg_fn("step_regions_pops", &call_step_regions_pops, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {{GDEXTENSION_VARIANT_TYPE_DICTIONARY, "params"}});
    reg_fn("step_ai_countries", &call_step_ai_countries, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {{GDEXTENSION_VARIANT_TYPE_DICTIONARY, "params"}});
    reg_fn("compute_world_prestige_ranks", &call_compute_world_prestige_ranks, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {{GDEXTENSION_VARIANT_TYPE_DICTIONARY, "params"}});
    reg_fn("hit_test_region_batch", &call_hit_test_region_batch, GDEXTENSION_VARIANT_TYPE_INT, {{GDEXTENSION_VARIANT_TYPE_DICTIONARY, "params"}});
    reg_fn("transform_packed_points", &call_transform_packed_points, GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, {
        {GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, "pts"},
        {GDEXTENSION_VARIANT_TYPE_VECTOR2, "offset"},
        {GDEXTENSION_VARIANT_TYPE_VECTOR2, "scale"},
    });
}

static void init_level(void *, GDExtensionInitializationLevel p_level) {
    if (p_level == GDEXTENSION_INITIALIZATION_SCENE) {
        register_classes();
    }
}

static void deinit_level(void *, GDExtensionInitializationLevel) {}

}  // namespace msim

extern "C" {

#ifdef _WIN32
__declspec(dllexport)
#endif
GDExtensionBool manifest_sim_init(
    GDExtensionInterfaceGetProcAddress p_get_proc_address,
    GDExtensionClassLibraryPtr p_library,
    GDExtensionInitialization *r_initialization
) {
    if (!msim::g_api.init(p_get_proc_address, p_library)) {
        return 0;
    }
    r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    r_initialization->userdata = nullptr;
    r_initialization->initialize = &msim::init_level;
    r_initialization->deinitialize = &msim::deinit_level;
    return 1;
}

}

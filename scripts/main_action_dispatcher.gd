extends RefCounted
## Domain-structured UI/game action router extracted from main.gd.
## Routes UI/Camera, Economy/Buildings, Politics/Tech, Diplomacy/Colonization, and Military actions cleanly.

const Data = preload("res://scripts/game_data.gd")


static func dispatch(main, action: String, args: Array) -> void:
	if not _try_ui_and_navigation(main, action, args):
		if not _try_economy_and_buildings(main, action, args):
			if not _try_politics_and_society(main, action, args):
				if not _try_diplomacy_and_colonies(main, action, args):
					_try_military(main, action, args)
	main._queue_ui_redraw()


static func _try_ui_and_navigation(main, action: String, args: Array) -> bool:
	match action:
		"noop":
			pass
		"switch_tab":
			main.switch_tab(str(args[0]))
		"set_layer":
			main.set_layer(str(args[0]))
		"change_zoom":
			main.change_zoom(float(args[0]))
		"reset_camera":
			main.reset_camera()
		"toggle_right_panel":
			main.toggle_right_panel()
		"set_speed":
			main.set_speed(int(args[0]))
		"toggle_pause":
			main.toggle_pause()
		"advance_day":
			main.advance_day()
		"advance_week":
			main.advance_week()
		"save_campaign":
			main.save_campaign()
		"load_campaign":
			main.load_campaign(str(args[0]) if args.size() > 0 else "user://campaign.json")
		"open_modal":
			main.open_modal(str(args[0]))
		"close_modal":
			main.close_modal()
		"start_country":
			main.start_country(str(args[0]))
		"new_campaign":
			main.new_campaign()
		"save_and_quit":
			main.save_and_quit()
		"set_build_queue_filter":
			main.build_queue_filter = str(args[0])
			main.build_queue_page = 0
		"set_build_queue_page":
			main.build_queue_page = int(args[0])
		"focus_selected_region":
			if main.atlas != null:
				main.atlas.smooth_focus_region(str(args[0]))
				main._last_cam_sig = main._map_sig()
			if args.size() > 1 and bool(args[1]):
				main.close_modal()
		"set_build_view":
			main.build_view = str(args[0])
			main.build_page = 0
			main.macro_state_page = 0
			main.national_bld_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_macro_state_page":
			main.macro_state_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_national_bld_page":
			main.national_bld_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_filter":
			main.build_filter = str(args[0])
			main.build_page = 0
			main.national_bld_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"set_tech_filter":
			main.tech_filter = "生产" if str(args[0]) == "全部" else str(args[0])
			main.tech_page = 0
			main.tech_scroll_x = 0.0
			main.tech_scroll_y = 0.0
			main.selected_tech_id = main._default_tech_for_branch(main.tech_filter)
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"set_dip_filter":
			main.dip_filter = str(args[0])
			main.dip_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"set_build_page":
			main.build_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_market_page":
			main.market_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_budget_page":
			main.budget_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_politics_page":
			main.politics_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_decree_state_page":
			main.decree_state_page = maxi(0, int(args[0]))
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_tech_page":
			main.tech_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_dip_page":
			main.dip_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_sub_page":
			main.sub_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_fdi_page":
			main.fdi_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_journal_page":
			main.journal_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_country_page":
			main.country_page = int(args[0])
		"set_company_page":
			main.company_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_decision_page":
			main.decision_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_colony_page":
			main.colony_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_agitator_page":
			main.agitator_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_active_ag_page":
			main.active_ag_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_pop_ig_page":
			main.pop_ig_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_inst_page":
			main.inst_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_bloc_prin_page":
			main.bloc_prin_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_bloc_cand_page":
			main.bloc_cand_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_hotspot_page":
			main.hotspot_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_ally_page":
			main.ally_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_commander_page":
			main.commander_page = int(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.72)
		"set_politics_filter":
			main.politics_filter = str(args[0])
			main.politics_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"set_politics_view":
			main.politics_view = str(args[0])
			main.inst_page = 0
			main.decree_state_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_market_view":
			main.market_view = str(args[0])
			main.market_page = 0
			main.budget_page = 0
			main.forex_page = 0
			main.zone_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_forex_page":
			main.forex_page = int(args[0])
		"set_zone_page":
			main.zone_page = int(args[0])
		"set_forex_filter":
			main.forex_filter = str(args[0])
			main.forex_page = 0
		"set_market_filter":
			main.market_filter = str(args[0])
			main.market_page = 0
		"set_society_view":
			main.society_view = str(args[0])
			main.agitator_page = 0
			main.active_ag_page = 0
			main.pop_ig_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"open_migration_view":
			if main.modal != "" and not (main.modal in ["event", "civil_war_crisis", "war_treaty"]):
				main.close_modal()
			main.society_view = "migration"
			main.switch_tab("population")
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"dismiss_migration_banner":
			main.migration_banner = {}
			main.migration_banner_time = 0.0
		"set_progress_view":
			main.progress_view = str(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_dip_view":
			main.dip_view = str(args[0])
			main.dip_page = 0
			main.bloc_prin_page = 0
			main.bloc_cand_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_journal_view":
			main.journal_view = str(args[0])
			main.journal_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_country_filter":
			main.country_filter = str(args[0])
			main.country_page = 0
		"dismiss_opening_brief":
			main.opening_brief_dismissed = true
		"set_modal_country_tab":
			main.modal_country_tab = str(args[0])
			main.modal_list_page = 0
		"set_modal_state_tab":
			main.modal_state_tab = str(args[0])
			main.modal_list_page = 0
			main.modal_buildings_page = 0
			main.modal_market_page = 0
			main.modal_state_detail_bid = ""
		"set_modal_state_bld_filter":
			main.modal_state_bld_filter = str(args[0])
			main.modal_buildings_page = 0
			main.modal_state_detail_bid = ""
		"set_modal_list_page":
			main.modal_list_page = int(args[0])
		"set_modal_buildings_page":
			main.modal_buildings_page = int(args[0])
		"set_modal_market_page":
			main.modal_market_page = int(args[0])
		"open_drawer_tab":
			main.close_modal()
			if args.size() > 1 and str(args[0]) == "politics":
				main.politics_view = str(args[1])
			main.switch_tab(str(args[0]))
		"campaign_boost":
			main.campaign_boost(str(args[0]))
		"set_rank_mode":
			var next_rm := str(args[0])
			if main.rank_mode != next_rm:
				main.rank_mode = next_rm
				main.rank_page = 0
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_rank_sort":
			var next_sk := str(args[0])
			if next_sk == "goods_crowns":
				main.rank_mode = "goods_crowns"
				main.rank_page = 0
			else:
				main.rank_mode = "countries"
				if main.rank_sort_by == next_sk:
					main.rank_sort_desc = not main.rank_sort_desc
				else:
					main.rank_sort_by = next_sk
					main.rank_sort_desc = (next_sk != "name")
				main.rank_page = 0
		"jump_rank_player":
			main.rank_mode = "countries"
			var st_res: Dictionary = main.sim.world_country_statistics(main.rank_sort_by, true, main.rank_sort_desc)
			var st_rows: Array = st_res.get("rows", [])
			var p_idx := 0
			for ri in range(st_rows.size()):
				if bool(st_rows[ri].get("is_player", false)):
					p_idx = ri
					break
			var max_r: int = int(main.get_meta("_stats_max_row")) if main.has_meta("_stats_max_row") else maxi(0, st_rows.size() - 16)
			main.rank_page = clampi(p_idx - 4, 0, max_r)
		"set_rank_page":
			main.rank_page = maxi(0, int(args[0]))
		"cycle_treaty_partner_page":
			main.treaty_partner_page = maxi(0, main.treaty_partner_page + int(args[0]))
		"set_military_view":
			main.military_view = str(args[0])
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.42)
		"set_march_target_page":
			main.march_target_page = maxi(0, int(args[0]))
		"set_fleet_node_page":
			main.fleet_node_page = maxi(0, int(args[0]))
		"toggle_observer_mode":
			main.toggle_observer_mode()
		_:
			return false
	return true

static func _try_economy_and_buildings(main, action: String, args: Array) -> bool:
	match action:
		"tax":
			main.tax(int(args[0]))
		"build":
			main.build(str(args[0]))
		"cancel_build":
			main.cancel_build(int(args[0]))
		"toggle_gov_construction":
			main.toggle_gov_construction()
		"move_build":
			var to_ext: bool = bool(args[2]) if args.size() >= 3 else false
			main.move_build(int(args[0]), int(args[1]), to_ext)
		"set_tariff":
			main.set_tariff(str(args[0]), int(args[1]))
		"privatize":
			main.privatize(str(args[0]))
		"set_method":
			main.set_method(str(args[0]), str(args[1]))
		"found_company":
			main.found_company(str(args[0]))
		"enact":
			main.enact(str(args[0]))
		"make_peace":
			main.make_peace()
		"back_down":
			main.back_down()
		"issue_bond":
			if main.sim.issue_bond(50000.0):
				main.notify("已发行 £50,000 国债，国库现款到账，将按周付息。")
			else:
				main.notify(main.sim.last_error)
		"repay_bond":
			if main.sim.repay_bond(50000.0):
				main.notify("已偿还 £50,000 国债。")
			else:
				main.notify(main.sim.last_error)
		"set_macro_cat":
			main.macro_cat = str(args[0])
			main.macro_state_page = 0
			var first_b = main._first_macro_building_for_cat(main.macro_cat)
			if first_b != "":
				main.macro_bid = first_b
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"select_macro_bid":
			main.macro_bid = str(args[0])
			var mspec: Dictionary = Data.BUILDINGS.get(main.macro_bid, {})
			if not mspec.is_empty():
				main.macro_cat = str(mspec.get("group", main.macro_cat))
			main.macro_state_page = 0
			if args.size() > 1 and bool(args[1]):
				main.build_view = "macro"
			main._drawer_tab_fade = minf(main._drawer_tab_fade, 0.58)
		"build_in_region":
			main.build_in_region(str(args[0]), str(args[1]))
		"demolish_in_region":
			main.modal_demolish(str(args[0]), str(args[1]))
		"batch_set_method":
			main.batch_set_method(str(args[0]), str(args[1]))
		"open_macro_for_good":
			main.open_macro_for_good(str(args[0]))
		"set_monetary_standard":
			main.set_monetary_standard_action(str(args[0]))
		"toggle_consumption_tax":
			main.toggle_consumption_tax(str(args[0]))
		"buy_forex":
			main.buy_forex_action(str(args[0]), float(args[1]) if args.size() > 1 else 25000.0)
		"sell_forex":
			main.sell_forex_action(str(args[0]), float(args[1]) if args.size() > 1 else 25000.0)
		"redeem_forex_gold":
			main.redeem_forex_gold_action(str(args[0]), float(args[1]) if args.size() > 1 else 25000.0)
		"create_currency_zone":
			main.create_currency_zone_action()
		"invite_currency_zone":
			main.invite_currency_zone_action(str(args[0]))
		"join_currency_zone":
			main.join_currency_zone_action(str(args[0]))
		"leave_currency_zone":
			main.leave_currency_zone_action()
		"set_market_sort":
			var ns := str(args[0])
			if main.market_sort == ns:
				main.market_sort_desc = not main.market_sort_desc
			else:
				main.market_sort = ns
				main.market_sort_desc = (ns != "name")
			main.market_page = 0
		"select_country_preview":
			main.preview_country = str(args[0])
		"inspect_country":
			main.open_country_modal(str(args[0]))
		"prospect_region":
			main.sim.prospect_region(str(args[0]))
			main._queue_ui_redraw()
		"conciliate_region":
			main.sim.conciliate_minorities(str(args[0]))
			main._queue_ui_redraw()
		"inspect_state":
			main.open_state_modal(str(args[0]))
		"open_building_detail":
			main.modal_state_detail_bid = str(args[0])
		"close_building_detail":
			main.modal_state_detail_bid = ""
		"modal_build":
			main.modal_build(str(args[0]), str(args[1]))
		"modal_demolish":
			main.modal_demolish(str(args[0]), str(args[1]))
		"modal_cancel_queue":
			main.modal_cancel_queue(str(args[0]), str(args[1]))
		"modal_privatize":
			main.modal_privatize(str(args[0]), str(args[1]))
		"modal_toggle_subsidy":
			main.modal_toggle_subsidy(str(args[0]), str(args[1]))
		"modal_toggle_subsidy_all":
			main.modal_toggle_subsidy_all(str(args[0]))
		"modal_nationalize":
			main.modal_nationalize(str(args[0]), str(args[1]), bool(args[2]) if args.size() > 2 else true)
		"set_gov_wage":
			main.set_gov_wage(int(args[0]))
		"set_mil_wage":
			main.set_mil_wage(int(args[0]))
		"modal_set_method":
			main.modal_set_method(str(args[0]), str(args[1]), str(args[2]))
		"set_subvention":
			main.set_subvention(str(args[0]), int(args[1]))
		"grant_charter":
			main.grant_charter(str(args[0]), str(args[1]))
		"toggle_statistics":
			if main.modal != "":
				main.close_modal()
			if main.tab == "statistics":
				main.switch_tab("overview")
			else:
				main.rank_mode = "countries"
				main.rank_page = 0
				main.switch_tab("statistics")
		"open_rankings":
			main.modal = ""
			main.rank_mode = "countries"
			main.rank_page = 0
			main.switch_tab("statistics")
		"open_goods_leaderboard":
			main.modal = ""
			main.market_view = "goods"
			main.switch_tab("market")
		"company_acquire_level":
			if main.sim.company_acquire_level(str(args[0])):
				main.notify_routine("特许公司总部注资扩股完成！")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"found_exchange":
			if main.sim.found_exchange(str(args[0])):
				main.notify_routine("全国性证券交易所正式挂牌开市！")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"ipo_company":
			var ipo_ex: String = str(args[1]) if args.size() > 1 else ""
			if main.sim.ipo_company(str(args[0]), ipo_ex):
				main.notify_routine("特许公司已成功完成 IPO 上市募资！")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"buy_stock":
			var b_sh: int = int(args[1]) if args.size() > 1 else 100
			if main.sim.buy_stock(str(args[0]), b_sh):
				main.notify_routine("已购入证券股份 %d 股。" % b_sh)
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"sell_stock":
			var s_sh: int = int(args[1]) if args.size() > 1 else 100
			if main.sim.sell_stock(str(args[0]), s_sh):
				main.notify_routine("已减持证券股份 %d 股。" % s_sh)
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"disband_company":
			if main.sim.disband_company(str(args[0])):
				main.notify_routine("特许公司已清算解散。")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"build_leverage":
			main.build_leverage(str(args[0]))
		"launch_naval_invasion":
			main.launch_naval_invasion(str(args[0]), str(args[1]) if args.size() > 1 else "", str(args[2]) if args.size() > 2 else "")
		"cycle_mobilization_group":
			if main.sim.cycle_mobilization_group(str(args[0]), str(args[1])):
				main.notify_routine("已切换军团战地动员补给配置。")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"move_capital":
			main.move_capital(str(args[0]))
		"move_market_capital":
			main.move_market_capital(str(args[0]))
		_:
			return false
	return true

static func _try_politics_and_society(main, action: String, args: Array) -> bool:
	match action:
		"research_tech":
			main.research_tech(str(args[0]))
		"amend_law":
			main.amend_law(str(args[0]))
		"cancel_law":
			main.cancel_law_action()
		"build_institution":
			if main.sim.build_institution(str(args[0])):
				main.notify("已在首都动工兴建机构，工期见机构卡片。")
			else:
				main.notify(main.sim.last_error)
			main._queue_ui_redraw()
		"choose_event":
			main.choose_event(int(args[0]))
		"select_tech_node":
			var tech_id_s: String = str(args[0])
			main.selected_tech_id = tech_id_s
			var as_queue: bool = (args.size() > 1 and bool(args[1])) or main._last_click_shift
			if as_queue:
				main.queue_research_tech(tech_id_s)
			else:
				main.click_research_tech(tech_id_s)
			main._queue_ui_redraw()
		"click_research_tech":
			main.click_research_tech(str(args[0]))
		"queue_research_tech":
			main.queue_research_tech(str(args[0]))
		"remove_research_queue":
			if main.sim.remove_from_research_queue(str(args[0])):
				main.notify_routine("已将该科技移出研究队列。")
			main._queue_ui_redraw()
		"clear_research_queue":
			main.sim.clear_research_queue()
			main.notify_routine("已清空研究队列。")
			main._queue_ui_redraw()
		"scroll_tech_tree":
			if args.size() >= 2:
				main.tech_scroll_x = clampf(main.tech_scroll_x + float(args[0]), 0.0, 2600.0)
				main.tech_scroll_y = clampf(main.tech_scroll_y + float(args[1]), 0.0, 2600.0)
			elif args.size() == 1:
				main.tech_scroll_x = clampf(float(args[0]), 0.0, 2600.0)
			main._queue_ui_redraw()
		"jump_tech_era":
			main.tech_scroll_y = clampf(float(args[0]), 0.0, 2600.0)
			main._queue_ui_redraw()
		"switch_research":
			main.switch_research_tech(str(args[0]))
		"toggle_gov_ig":
			main.toggle_gov_ig(str(args[0]))
		"change_institution":
			main.change_institution(str(args[0]), int(args[1]))
		"toggle_party_gov":
			main.toggle_party_gov(str(args[0]))
		"replace_ig_leader":
			main.replace_ig_leader(str(args[0]))
		"invite_agitator":
			main.invite_agitator(str(args[0]))
		"exile_agitator":
			main.exile_agitator(str(args[0]))
		"grant_agitator_leadership":
			main.grant_agitator_leadership(str(args[0]))
		"bolster_ig":
			if args.size() >= 2:
				main.bolster_ig(str(args[0]), int(args[1]))
		"enact_decision":
			main.enact_decision(str(args[0]))
		"toggle_exchange_foreign_open":
			if main.sim.toggle_exchange_foreign_open(str(args[0])):
				main.notify_routine("交易所外资准入政策已更新。")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"toggle_decree":
			main.toggle_decree(str(args[0]), str(args[1]))
		"clear_selection":
			main.selected_army_ids.clear()
			main.selected_fleet_ids.clear()
			main._awaiting_deploy_target = false
			main._queue_ui_redraw()
		_:
			return false
	return true

static func _try_diplomacy_and_colonies(main, action: String, args: Array) -> bool:
	match action:
		"set_strait_policy":
			if args.size() >= 2 and main.sim != null:
				if main.sim.set_strait_policy(str(args[0]), str(args[1])):
					var st_d: Dictionary = main.sim.get_strait_detail(str(args[0]))
					main.notify("%s · %s" % [str(st_d.get("short_name", "")), str(st_d.get("policy_name", ""))])
					if main.map_view != null:
						main.map_view.queue_redraw()
		"set_strait_routing_mode":
			if args.size() >= 1 and main.sim != null:
				var m_id: String = str(args[0])
				if main.sim.set_strait_routing_mode(m_id):
					var m_nm: String = str(Data.STRAIT_ROUTING_MODES.get(m_id, {}).get("name", m_id))
					main.notify("海运航道策略已切换为：%s" % m_nm)
					if main.map_view != null:
						main.map_view.queue_redraw()
				else:
					main.notify(main.sim.last_error)
		"diplomatic_action":
			main.diplomatic_action(str(args[0]))
		"damage_relations":
			main.damage_relations_action(str(args[0]))
		"expel_diplomats":
			main.expel_diplomats_action(str(args[0]))
		"toggle_rival":
			main.toggle_rival_action(str(args[0]))
		"begin_play":
			main.begin_play(str(args[0]), str(args[1]))
		"open_play_goals":
			main.open_modal("play_goals")
		"reject_treaty":
			main.reject_treaty()
		"add_state_to_play":
			main.add_state_to_play(str(args[0]))
		"sway_ally":
			main.sway_ally(str(args[0]))
		"intimidate_play":
			main.intimidate_play()
		"annex_subject":
			main.annex_subject(str(args[0]))
		"arm_colony_target":
			main._awaiting_colony_target = not main._awaiting_colony_target
			if main._awaiting_colony_target:
				main.colony_targets = {}
				for item in main.sim.colonizable_regions():
					main.colony_targets[str(item.id)] = true
				main.switch_tab("overview")
				main.notify_routine("殖民瞄准：点击地图上的未建制领地开始拓殖（右键取消）")
			else:
				main.colony_targets = {}
			main._queue_ui_redraw()
		"press_colonial_claim":
			main.sim.press_colonial_claim(str(args[0]))
			main._queue_ui_redraw()
		"hold_colonial_congress":
			main.sim.hold_colonial_congress()
			main._queue_ui_redraw()
		"modal_foreign_invest":
			main.modal_foreign_invest(str(args[0]), str(args[1]), str(args[2]))
		"modal_begin_play":
			main.close_modal()
			main.begin_play(str(args[0]), str(args[1]))
		"sign_treaty":
			main.sign_treaty(str(args[0]), str(args[1]))
		"open_treaty_workbench":
			if not args.is_empty() and str(args[0]) != "":
				if main.treaty_target_cid != str(args[0]):
					main.treaty_target_cid = str(args[0])
					main.treaty_draft_clauses.clear()
			main.modal = ""
			main.dip_view = "treaty_desk"
			main.switch_tab("diplomacy")
		"select_treaty_partner":
			var next_p := str(args[0])
			if next_p != "" and next_p != main.treaty_target_cid:
				main.treaty_target_cid = next_p
				main.treaty_draft_clauses.clear()
		"toggle_treaty_clause":
			var aid_t := str(args[0])
			if aid_t in main.treaty_draft_clauses:
				main.treaty_draft_clauses.erase(aid_t)
			else:
				if aid_t == "alliance" and ("defensive_pact" in main.treaty_draft_clauses):
					main.treaty_draft_clauses.erase("defensive_pact")
				elif aid_t == "defensive_pact" and ("alliance" in main.treaty_draft_clauses):
					main.treaty_draft_clauses.erase("alliance")
				main.treaty_draft_clauses.append(aid_t)
		"clear_treaty_draft":
			main.treaty_draft_clauses.clear()
		"ratify_treaty_draft":
			var res_t: Dictionary = main.sim.ratify_treaty_draft(main.treaty_target_cid, main.treaty_draft_clauses, {"weekly_payment": main.treaty_weekly_payment})
			if bool(res_t.get("ok", false)):
				main.treaty_draft_clauses.clear()
				main.notify("已正式签署 %s（共 %d 款）！" % [str(res_t.get("treaty_title", "联合条约")), Array(res_t.get("clauses", [])).size()])
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"create_bloc":
			main.create_bloc(str(args[0]))
		"set_bloc_principle":
			main.set_bloc_principle(str(args[0]))
		"upgrade_bloc_principle":
			if main.sim.upgrade_bloc_principle(str(args[0])):
				main.notify_routine("集团核心信条已成功晋升！")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"invite_to_bloc":
			main.invite_to_bloc(str(args[0]))
		"change_autonomy":
			main.change_autonomy(str(args[0]), int(args[1]))
		"start_colony":
			main.start_colony(str(args[0]))
		"abandon_colony":
			main.abandon_colony(str(args[0]))
		"declare_interest":
			main.declare_interest(str(args[0]))
		"remove_interest":
			main.remove_interest(str(args[0]))
		"foreign_invest_action":
			main.foreign_invest_action(str(args[0]), str(args[1]))
		_:
			return false
	return true

static func _try_military(main, action: String, args: Array) -> bool:
	match action:
		"mobilize":
			main.mobilize()
		"set_stance":
			main.set_stance(str(args[0]))
		"set_blockade":
			main.set_blockade(bool(args[0]))
		"enforce_goal":
			main.enforce_goal()
		"sign_war_treaty":
			main.sign_war_treaty()
		"concede":
			main.concede()
		"expand_army":
			main.expand_army()
		"expand_navy":
			main.expand_navy()
		"set_monetary_stance":
			main.set_monetary_stance_action(int(args[0]))
		"set_play_wargoal":
			main.set_play_wargoal(str(args[0]))
		"add_play_wargoal":
			main.add_play_wargoal(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"remove_play_wargoal":
			main.remove_play_wargoal(int(args[0]))
		"open_battle_details":
			main.battle_detail_idx = maxi(0, int(args[0]))
			main.open_modal("battle_details")
		"cycle_battle_detail":
			var fmax: int = maxi(1, main.sim.fronts.size() if not main.sim.fronts.is_empty() else main.sim.battles.size())
			main.battle_detail_idx = (main.battle_detail_idx + int(args[0]) + fmax) % fmax
			main._queue_ui_redraw()
		"resolve_civil_war":
			main.resolve_civil_war(str(args[0]))
		"deploy_selected":
			main._deploy_selected(str(args[0]))
		"arm_deploy_target":
			main._awaiting_deploy_target = not main._awaiting_deploy_target
			if main._awaiting_deploy_target and main.selected_army_ids.is_empty() and main.selected_fleet_ids.is_empty():
				main._awaiting_deploy_target = false
				main.notify("请先用左键拖动框选军团或舰队。")
			else:
				main.notify("请在地图上点击目标州，为所选部队下达进军指令（Esc 取消）。")
			main._queue_ui_redraw()
		"select_army":
			main.selected_army_idx = int(args[0])
		"select_fleet":
			main.selected_fleet_idx = int(args[0])
		"march_army":
			main.march_army(str(args[0]), str(args[1]))
		"set_army_posture":
			main.set_army_posture(str(args[0]), str(args[1]))
		"order_fleet":
			main.order_fleet(str(args[0]), str(args[1]), str(args[2]), str(args[3]) if args.size() > 3 else "")
		"recruit_commander":
			main.recruit_commander(str(args[0]))
		"assign_commander":
			main.assign_commander(str(args[0]), str(args[1]))
		"expand_formation_unit":
			main.expand_formation_unit(str(args[0]), str(args[1]))
		"upgrade_formation_unit_tier":
			if main.sim.upgrade_formation_unit_tier(str(args[0]), str(args[1])):
				main.notify_routine("部队装备代际换装完成！")
			elif main.sim.last_error != "":
				main.notify(main.sim.last_error)
		"transfer_formation_units":
			main.transfer_formation_units(str(args[0]), str(args[1]), str(args[2]), int(args[3]) if args.size() >= 4 else 1)
		_:
			return false
	return true

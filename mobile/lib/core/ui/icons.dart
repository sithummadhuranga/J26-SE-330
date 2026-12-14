import 'package:flutter/material.dart';

/// One place for every icon the redesign uses, named after the prototype's SVG symbols (`#m-*`).
/// These are the closest Material icons. Swap a mapping here to change it everywhere.
abstract final class WoundIcons {
  static const home = Icons.home_outlined;
  static const homeFill = Icons.home_rounded;
  static const patients = Icons.people_outline_rounded;
  static const patientsFill = Icons.people_rounded;
  static const clock = Icons.schedule_rounded;
  static const clockFill = Icons.watch_later_rounded;
  static const person = Icons.person_outline_rounded;
  static const personFill = Icons.person_rounded;
  static const personAlert = Icons.no_accounts_outlined;

  static const camera = Icons.photo_camera_outlined;
  static const wave = Icons.monitor_heart_outlined;
  static const phone = Icons.smartphone_rounded;
  static const sync = Icons.sync_rounded;
  static const cloudCheck = Icons.cloud_done_outlined;
  static const cloudSlash = Icons.cloud_off_outlined;

  static const warn = Icons.warning_amber_rounded;
  static const info = Icons.info_outline_rounded;
  static const lock = Icons.lock_outline_rounded;
  static const check = Icons.check_rounded;
  static const circle = Icons.circle_outlined;

  static const search = Icons.search_rounded;
  static const plus = Icons.add_rounded;
  static const close = Icons.close_rounded;
  static const chevronLeft = Icons.chevron_left_rounded;
  static const chevronRight = Icons.chevron_right_rounded;
  static const arrowDown = Icons.arrow_downward_rounded;
  static const arrowUp = Icons.arrow_upward_rounded;

  static const doc = Icons.description_outlined;
  static const book = Icons.menu_book_outlined;
  static const globe = Icons.language_rounded;
}

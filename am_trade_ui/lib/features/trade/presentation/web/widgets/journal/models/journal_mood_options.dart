import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';

class JournalMoodOptions {
  static Color _accent(BuildContext context) =>
      ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

  static Map<String, Map<String, dynamic>> getMoods(BuildContext context) {
    final colors = context.colors;
    final accent = _accent(context);
    return {
      'confident': {
        'emoji': '😊',
        'label': 'Confident',
        'color': colors.statusSuccess,
      },
      'neutral': {
        'emoji': '😐',
        'label': 'Neutral',
        'color': colors.statusNeutral,
      },
      'anxious': {
        'emoji': '😰',
        'label': 'Anxious',
        'color': colors.statusWarning,
      },
      'frustrated': {
        'emoji': '😤',
        'label': 'Frustrated',
        'color': colors.statusError,
      },
      'focused': {
        'emoji': '🎯',
        'label': 'Focused',
        'color': accent,
      },
      'tired': {
        'emoji': '😴',
        'label': 'Tired',
        'color': colors.textSecondary,
      },
    };
  }

  static Map<String, Map<String, dynamic>> getSentiments(
          BuildContext context) =>
      {
        'very_bearish': {
          'icon': Icons.trending_down,
          'label': 'Very Bearish',
          'color': context.colors.statusError,
        },
        'bearish': {
          'icon': Icons.south_east,
          'label': 'Bearish',
          'color': context.colors.statusWarning,
        },
        'neutral': {
          'icon': Icons.remove,
          'label': 'Neutral',
          'color': context.colors.statusNeutral,
        },
        'bullish': {
          'icon': Icons.north_east,
          'label': 'Bullish',
          'color': context.colors.statusSuccess,
        },
        'very_bullish': {
          'icon': Icons.trending_up,
          'label': 'Very Bullish',
          'color': context.colors.statusSuccess,
        },
      };

  static List<Map<String, dynamic>> getTags(BuildContext context) {
    final colors = context.colors;
    final accent = _accent(context);
    return [
      {'label': 'Breakout', 'color': accent},
      {'label': 'Pullback', 'color': colors.statusSuccess},
      {'label': 'Reversal', 'color': colors.statusWarning},
      {'label': 'Swing', 'color': colors.statusSuccess},
      {'label': 'Scalp', 'color': colors.statusError},
      {'label': 'Intraday', 'color': accent},
      {'label': 'Equity', 'color': colors.statusInfo},
      {'label': 'Options', 'color': accent},
      {'label': 'OR', 'color': ModuleColors.market},
      {'label': 'Daily Routine', 'color': colors.statusNeutral},
      {'label': 'Breakdown', 'color': colors.statusError},
      {'label': 'Profit', 'color': colors.statusSuccess},
      {'label': 'Loss', 'color': colors.statusError},
      {'label': 'Lesson', 'color': accent},
      {'label': 'Mistake', 'color': colors.statusWarning},
      {'label': 'Good Entry', 'color': colors.statusSuccess},
      {'label': 'Bad Entry', 'color': colors.statusError},
      {'label': 'Patience', 'color': colors.statusNeutral},
      {'label': 'FOMO', 'color': colors.statusError},
      {'label': 'Revenge', 'color': colors.statusError},
      {'label': 'Discipline', 'color': accent},
      {'label': 'Analysis', 'color': accent},
      {'label': 'Pattern', 'color': colors.statusWarning},
      {'label': 'Support/Resistance', 'color': accent},
    ];
  }

  static const Map<String, Map<String, dynamic>> moodsStatic = {
    'confident': {'emoji': '😊', 'label': 'Confident'},
    'neutral': {'emoji': '😐', 'label': 'Neutral'},
    'anxious': {'emoji': '😰', 'label': 'Anxious'},
    'frustrated': {'emoji': '😤', 'label': 'Frustrated'},
    'focused': {'emoji': '🎯', 'label': 'Focused'},
    'tired': {'emoji': '😴', 'label': 'Tired'},
  };
}

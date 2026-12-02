import 'package:flutter/material.dart';

class CharacterDefinition {
  final String id;
  final String name;
  final String unlockCondition;
  final String description;
  final Color color;

  const CharacterDefinition({
    required this.id,
    required this.name,
    required this.unlockCondition,
    required this.description,
    required this.color,
  });
}

const List<CharacterDefinition> characters = [
  CharacterDefinition(
    id: 'recipea',
    name: 'Recipea',
    color: Color(0xFF2E7D32),
    unlockCondition: 'Your guide from the start',
    description: 'Your culinary companion from day one. Always ready with a recipe and a word of encouragement.',
  ),
  CharacterDefinition(
    id: 'carl',
    name: 'Carl',
    color: Color(0xFF8D6E63),
    unlockCondition: 'Create your first recipe',
    description: 'A no-fuss home cook. Believes every great meal begins with a single recipe written down.',
  ),
  CharacterDefinition(
    id: 'poppy',
    name: 'Poppy',
    color: Color(0xFF7B1FA2),
    unlockCondition: 'Add a photo to a recipe',
    description: "A food photographer at heart. If it doesn't look as good as it tastes, it isn't finished yet.",
  ),
  CharacterDefinition(
    id: 'fry',
    name: 'Fry',
    color: Color(0xFF388E3C),
    unlockCondition: 'Use the meal plan for the first time',
    description: 'The ultimate meal prepper. Never leaves Sunday without a plan — and always eats better for it.',
  ),
  CharacterDefinition(
    id: 'tony',
    name: 'Tony',
    color: Color(0xFFE91E63),
    unlockCondition: 'Create a custom tag or category',
    description: "An opinionated organizer. If the right tag doesn't exist, create it. Order is everything.",
  ),
  CharacterDefinition(
    id: 'stirring',
    name: 'Stirring',
    color: Color(0xFF5C6BC0),
    unlockCondition: 'Link a recipe as a component',
    description: 'The harmony seeker. Believes every dish gets better when it borrows a little something from another.',
  ),
  CharacterDefinition(
    id: 'mr_cutter',
    name: 'Mr. Cutter',
    color: Color(0xFFBF360C),
    unlockCondition: 'Export a recipe for the first time',
    description: "A generous sharer. What's a great recipe worth if you can't pass it along to someone who needs it?",
  ),
  CharacterDefinition(
    id: 'ms_bakewell',
    name: 'Ms. Bakewell',
    color: Color(0xFFF57C00),
    unlockCondition: 'Generate a shopping list',
    description: 'The logistics expert. Never goes shopping without a list — and never comes back short on ingredients.',
  ),
  CharacterDefinition(
    id: 'soupster',
    name: 'Soupster',
    color: Color(0xFF0097A7),
    unlockCondition: 'Export the full database',
    description: 'An archivist at heart. Everything backed up, nothing forgotten. Good recipes deserve to last.',
  ),
];

CharacterDefinition? characterById(String id) {
  try {
    return characters.firstWhere((c) => c.id == id);
  } catch (_) {
    return null;
  }
}

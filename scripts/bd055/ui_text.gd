extends RefCounted

const PREFERENCES := preload("res://scripts/settings_manager.gd")

const MESSAGES := {
	"accessibility": ["Accesibilidad", "Accessibility", "Acessibilidade", "Accessibilité"],
	"paused": ["Partida en pausa", "Game paused", "Jogo em pausa", "Partie en pause"],
	"load": ["Cargar partida", "Load game", "Carregar jogo", "Charger la partie"],
	"retry": ["Reiniciar desde el checkpoint", "Restart from checkpoint", "Reiniciar do ponto de controle", "Reprendre au point de contrôle"],
	"retry_confirm": ["Se perderá el progreso desde el último checkpoint.", "Progress since the last checkpoint will be lost.", "O progresso desde o último ponto será perdido.", "La progression depuis le dernier point sera perdue."],
	"no_checkpoint": ["Todavía no hay un guardado.", "No saved game yet.", "Ainda não há jogo salvo.", "Aucune sauvegarde pour le moment."],
	"last_checkpoint": ["Último checkpoint", "Last checkpoint", "Último ponto de controle", "Dernier point de contrôle"],
	"finished": ["Partida completada", "Game completed", "Jogo concluído", "Partie terminée"],
	"loading": ["Cargando…", "Loading…", "Carregando…", "Chargement…"],
	"preset": ["Perfil de renderizado", "Rendering preset", "Perfil de renderização", "Profil de rendu"],
	"voice_radio": ["Voz y radio", "Voice and radio", "Voz e rádio", "Voix et radio"],
	"subtitles": ["Subtítulos de diálogo", "Dialogue subtitles", "Legendas de diálogo", "Sous-titres des dialogues"],
	"subtitle_size": ["Tamaño del texto", "Text size", "Tamanho do texto", "Taille du texte"],
	"subtitle_opacity": ["Opacidad del fondo", "Caption background opacity", "Opacidade do fundo", "Opacité du fond"],
	"captions": ["Indicaciones sonoras direccionales", "Directional sound captions", "Legendas sonoras direcionais", "Indications sonores directionnelles"],
	"reduced_motion": ["Reducir movimiento de cámara y transiciones", "Reduce camera and transition motion", "Reduzir movimento de câmera e transições", "Réduire les mouvements et transitions"],
	"prompt_contrast": ["Interacciones de alto contraste", "High-contrast interaction prompts", "Interações de alto contraste", "Interactions à contraste élevé"],
	"reset": ["Restaurar valores", "Restore defaults", "Restaurar padrões", "Rétablir les valeurs par défaut"],
	"reset_pending": ["Valores restablecidos. Guarda para aplicar.", "Defaults restored. Save to apply.", "Padrões restaurados. Salve para aplicar.", "Valeurs rétablies. Enregistrez pour appliquer."],
	"settings_saved": ["Ajustes guardados", "Settings saved", "Configurações salvas", "Réglages enregistrés"],
	"settings_error": ["No se pudieron escribir los ajustes en disco.", "Could not write settings to disk.", "Não foi possível gravar as configurações.", "Impossible d’enregistrer les réglages sur le disque."],
	"bind_prompt": ["%s · Pulsa una tecla. Esc cancela.", "%s · Press a key. Esc cancels.", "%s · Pressione uma tecla. Esc cancela.", "%s · Appuyez sur une touche. Échap annule."],
	"bind_conflict": ["Tecla asignada a %s. Elige otra.", "Key assigned to %s. Choose another.", "Tecla atribuída a %s. Escolha outra.", "Touche attribuée à %s. Choisissez-en une autre."],
	"bind_reserved": ["Tecla reservada para menús o prólogo.", "Key reserved for menus or prologue.", "Tecla reservada para menus ou prólogo.", "Touche réservée aux menus ou au prologue."],
	"action.move_forward": ["Avanzar", "Move forward", "Avançar", "Avancer"],
	"action.move_back": ["Retroceder", "Move back", "Recuar", "Reculer"],
	"action.move_left": ["Desplazarse a la izquierda", "Move left", "Mover para a esquerda", "Aller à gauche"],
	"action.move_right": ["Desplazarse a la derecha", "Move right", "Mover para a direita", "Aller à droite"],
	"action.interact": ["Interactuar", "Interact", "Interagir", "Interagir"],
	"action.toggle_flashlight": ["Linterna", "Flashlight", "Lanterna", "Lampe torche"],
	"action.crouch": ["Agacharse", "Crouch", "Agachar", "S’accroupir"],
	"action.sprint": ["Correr", "Sprint", "Correr", "Courir"],
	"action.field_map": ["Consultar mapa", "Open map", "Consultar mapa", "Ouvrir le plan"],
	"map": ["Mapa de The Grid", "The Grid map", "Mapa de The Grid", "Plan de The Grid"],
	"you_are_here": ["Tu posición", "Your position", "Sua posição", "Votre position"],
	"close_map": ["[%s] Cerrar mapa", "[%s] Close map", "[%s] Fechar mapa", "[%s] Fermer le plan"],
	"skip": ["Mantén Espacio o Esc para omitir  ·  P Pausa", "Hold Space or Esc to skip  ·  P Pause", "Segure Espaço ou Esc para pular  ·  P Pausa", "Maintenez Espace ou Échap pour passer  ·  P Pause"],
	"direction.left": ["Izquierda", "Left", "Esquerda", "Gauche"],
	"direction.right": ["Derecha", "Right", "Direita", "Droite"],
	"direction.front": ["Delante", "Ahead", "À frente", "Devant"],
	"direction.behind": ["Detrás", "Behind", "Atrás", "Derrière"],
	"caption.truck.door": ["Puerta del vehículo", "Vehicle door", "Porta do veículo", "Porte du véhicule"],
	"caption.reception.gate": ["Compuerta de superficie", "Surface gate", "Portão de superfície", "Porte de surface"],
	"caption.lift.depart": ["Cierre de la reja", "Lift gate closing", "Grade fechando", "Fermeture de la grille"],
	"caption.lift.arrive": ["Apertura de la reja", "Lift gate opening", "Grade abrindo", "Ouverture de la grille"],
	"caption.b01.purge": ["Purga B-01", "B-01 purge", "Purga B-01", "Purge B-01"],
	"caption.b02.resonance": ["Resonancia de Retorno", "Return Resonance", "Ressonância de Retorno", "Résonance de retour"],
	"chapter.bd051_intro": ["Acceso exterior", "Exterior Access", "Acesso externo", "Accès extérieur"],
	"chapter.grid_bd046": ["The Grid", "The Grid", "The Grid", "The Grid"],
	"checkpoint.bd051_intro.entry": ["Aproximación", "Approach", "Aproximação", "Approche"],
	"checkpoint.bd051_intro.gear": ["Equipamiento", "Equipment", "Equipamento", "Équipement"],
	"checkpoint.bd051_intro.exterior": ["Patio", "Courtyard", "Pátio", "Cour"],
	"checkpoint.bd051_intro.lift": ["Descenso", "Descent", "Descida", "Descente"],
	"checkpoint.grid_bd046.entry": ["Entrada Z0", "Z0 entrance", "Entrada Z0", "Entrée Z0"],
	"checkpoint.grid_bd046.reception": ["Recepción", "Reception", "Recepção", "Réception"],
	"checkpoint.grid_bd046.calibrated": ["Panel auxiliar calibrado", "Aux panel calibrated", "Painel auxiliar calibrado", "Panneau auxiliaire étalonné"],
	"checkpoint.grid_bd046.powered": ["Extracción", "Extraction", "Extração", "Extraction"],
}

const INTEGRATION := {
	"audio.heading": ["Escucha experimental", "Experimental audition", "Escuta experimental", "Écoute expérimentale"],
	"audio.description": ["Compara las muestras BD-050.8. La campaña conserva su mezcla.", "Compare BD-050.8 samples. The campaign uses its existing mix.", "Compare as amostras BD-050.8. A campanha mantém sua mixagem.", "Comparez les extraits BD-050.8. La campagne garde son mixage."],
	"audio.cue": ["Muestra", "Sample", "Amostra", "Extrait"],
	"audio.edition": ["Versión", "Version", "Versão", "Version"],
	"audio.original": ["Original", "Original", "Original", "Original"],
	"audio.play": ["Escuchar", "Play", "Ouvir", "Écouter"],
	"audio.stop": ["Detener", "Stop", "Parar", "Arrêter"],
	"audio.open": ["Apertura de puerta", "Door opening", "Abertura da porta", "Ouverture de porte"],
	"audio.close": ["Cierre de puerta", "Door closing", "Fechamento da porta", "Fermeture de porte"],
	"audio.purge": ["Purga B-01", "B-01 purge", "Purga B-01", "Purge B-01"],
	"audio.ambience": ["Ambiente industrial", "Industrial ambience", "Ambiente industrial", "Ambiance industrielle"],
}

static func register_locales() -> void:
	for index in PREFERENCES.LANGUAGES.size():
		var translation := Translation.new()
		translation.locale = PREFERENCES.LANGUAGES[index]
		for key in MESSAGES:
			translation.add_message("bd055." + key, MESSAGES[key][index])
		for key in INTEGRATION:
			translation.add_message("bd056." + key, INTEGRATION[key][index])
		TranslationServer.add_translation(translation)

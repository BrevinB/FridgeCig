package co.brevinb.fridgecig.ui.add

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.AddAPhoto
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuAnchorType
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.data.NewDrink
import co.brevinb.fridgecig.logic.EntryValidator
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.logic.RegularCokeShame
import co.brevinb.fridgecig.model.DrinkCategory
import co.brevinb.fridgecig.model.DrinkRating
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.SpecialEdition
import co.brevinb.fridgecig.model.SpecialEditionCategory
import co.brevinb.fridgecig.model.StateCan
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.model.isStateCanEligible
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.FcIconView
import co.brevinb.fridgecig.ui.components.SectionHeader
import co.brevinb.fridgecig.ui.icon
import co.brevinb.fridgecig.ui.iconRes
import co.brevinb.fridgecig.ui.symbolIcon
import co.brevinb.fridgecig.ui.theme.composeColor
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun AddDrinkSheet(state: UiState, vm: AppViewModel, initialType: DrinkType?, onDismiss: () -> Unit) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    val recent = state.mostRecent

    var brand by remember { mutableStateOf(recent?.brand ?: state.brand) }
    var type by remember { mutableStateOf(initialType ?: recent?.type ?: DrinkType.REGULAR_CAN) }
    var category by remember { mutableStateOf(type.category) }
    var edition by remember { mutableStateOf<SpecialEdition?>(null) }
    var stateCode by remember { mutableStateOf<String?>(null) }
    var useCustomSize by remember { mutableStateOf(false) }
    var customText by remember { mutableStateOf("") }
    var rating by remember { mutableStateOf<DrinkRating?>(null) }
    var note by remember { mutableStateOf("") }
    var photo by remember { mutableStateOf<Uri?>(null) }
    var time by remember { mutableStateOf<LocalTime?>(null) }
    var showTimePicker by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<EntryValidator.Result?>(null) }
    var saving by remember { mutableStateOf(false) }
    var confirmStray by remember { mutableStateOf(false) }
    var priceText by remember { mutableStateOf("") }
    var place by remember { mutableStateOf<co.brevinb.fridgecig.guide.GuideCandidate?>(null) }
    var verifyPlace by remember { mutableStateOf(false) }

    // Regular Coke is private unless they choose to confess, each time.
    var confess by remember(brand, photo == null) { mutableStateOf(false) }
    val socialProfile by co.brevinb.fridgecig.FridgeCigApp.instance.container.social.profile.collectAsState()
    val canConfess = brand.isRegularCoke && photo != null &&
        socialProfile?.let { it.shareDrinks && it.sharePhotosGlobally } == true

    val pickPhoto = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> if (uri != null) photo = uri }
    val brandColor = brand.composeColor()

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState, containerColor = MaterialTheme.colorScheme.background) {
        Column(
            Modifier.fillMaxWidth().statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Text("Log a drink", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)

            // Brand
            Column {
                SectionHeader("Brand")
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    BeverageBrand.loyal.forEach { b ->
                        FilterChip(
                            selected = brand == b,
                            onClick = { brand = b },
                            label = { Text(b.raw) },
                            leadingIcon = { Icon(painterResource(b.iconRes), null, Modifier.size(18.dp), tint = b.composeColor()) },
                        )
                    }
                }
                // Regular Coke is easy to find, but never one of the real choices above.
                if (brand.isRegularCoke) {
                    Row(
                        Modifier.padding(top = 10.dp).fillMaxWidth()
                            .background(brand.composeColor().copy(alpha = 0.15f), RoundedCornerShape(12.dp))
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(painterResource(brand.iconRes), null, Modifier.size(20.dp), tint = brand.composeColor())
                        Text(RegularCokeShame.PICKER_LINE, style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f).padding(horizontal = 10.dp))
                        TextButton(onClick = { brand = state.brand }) { Text("Undo") }
                    }
                } else {
                    val regular = BeverageBrand.REGULAR_COKE
                    val muted = MaterialTheme.colorScheme.onSurfaceVariant
                    Row(
                        Modifier.padding(top = 10.dp).fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(regular.composeColor().copy(alpha = 0.15f))
                            .clickable(role = Role.Button) { confirmStray = true }
                            .heightIn(min = 48.dp)
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(painterResource(regular.iconRes), null, Modifier.size(20.dp), tint = muted)
                        Text(
                            buildAnnotatedString {
                                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(regular.raw) }
                                append(" · ")
                                withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { append(RegularCokeShame.PICKER_TEASER) }
                            },
                            style = MaterialTheme.typography.bodySmall, color = muted,
                            modifier = Modifier.weight(1f).padding(horizontal = 10.dp),
                        )
                        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(18.dp), tint = muted)
                    }
                }
            }

            // Category + type
            Column {
                SectionHeader("Container")
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    DrinkCategory.entries.forEach { c ->
                        FilterChip(selected = category == c, onClick = { category = c }, label = { Text(c.raw) },
                            leadingIcon = { FcIconView(c.icon, null, MaterialTheme.colorScheme.onSurfaceVariant, 18.dp) })
                    }
                }
                Spacer(Modifier.height(12.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    category.types.forEach { t ->
                        TypeTile(t, selected = t == type, color = brandColor, metric = state.metric) {
                            type = t
                            if (!isStateCanEligible(edition, t)) stateCode = null
                        }
                    }
                }
            }

            // Special edition
            Column {
                SectionHeader("Special edition")
                EditionPicker(edition) { e ->
                    edition = e
                    if (!isStateCanEligible(e, type)) stateCode = null
                    // America 250 state cans only come as minis; nudge the container to match.
                    if (e == SpecialEdition.AMERICA_250 && type != DrinkType.MINI_CAN) {
                        type = DrinkType.MINI_CAN
                        category = DrinkCategory.CANS
                    }
                }
                if (isStateCanEligible(edition, type)) {
                    Spacer(Modifier.height(12.dp))
                    StatePicker(stateCode, collected = state.stateCans.filterValues { it.isCollected }.keys) { stateCode = it }
                }
            }

            // Size
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Custom size", fontWeight = FontWeight.SemiBold)
                        Text("Default: ${Volume.drink(type.ounces, state.metric)}", style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Switch(checked = useCustomSize, onCheckedChange = {
                        useCustomSize = it
                        if (it && customText.isBlank()) customText = Volume.inputText(type.ounces, state.metric)
                    })
                }
                if (useCustomSize) {
                    OutlinedTextField(
                        value = customText,
                        onValueChange = { customText = it.filter { c -> c.isDigit() || c == '.' || c == ',' }.take(6) },
                        suffix = { Text(Volume.inputUnit(state.metric)) },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
                    )
                }
            }

            // Price (Pro: Spending). Left empty, the drink costs its type's default.
            if (state.isPremium) {
                Column {
                    SectionHeader("Price")
                    val default = state.settings.prices[type.raw]
                    OutlinedTextField(
                        value = priceText,
                        onValueChange = { priceText = it.filter { c -> c.isDigit() || c == '.' || c == ',' }.take(7) },
                        placeholder = { Text(default?.let { "${co.brevinb.fridgecig.logic.Pricing.format(it)} (your default)" } ?: "Optional") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text("Only if this one cost something different. Set default prices in Stats → Spending.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }

            // Where from? Fountain and restaurant drinks only, like iOS.
            if (category.isRestaurant) {
                co.brevinb.fridgecig.ui.guide.WhereFromSection(type, brand, isNow = time == null, selected = place, verify = verifyPlace) { p, v ->
                    place = p
                    verifyPlace = v
                }
            }

            // Rating
            Column {
                SectionHeader("Rating")
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    DrinkRating.entries.forEach { r ->
                        val selected = rating == r
                        Column(
                            Modifier.weight(1f).clip(RoundedCornerShape(12.dp))
                                .background(if (selected) Color(r.color).copy(alpha = 0.2f) else MaterialTheme.colorScheme.surfaceContainerLow)
                                .border(if (selected) BorderStroke(1.5.dp, Color(r.color)) else BorderStroke(0.dp, Color.Transparent), RoundedCornerShape(12.dp))
                                .clickable { rating = if (selected) null else r }.padding(vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Row { repeat(r.value.coerceAtMost(3)) { Icon(Icons.Filled.Star, null, Modifier.size(10.dp), tint = Color(r.color)) } }
                            androidx.compose.foundation.text.BasicText(
                                r.displayName,
                                maxLines = 1,
                                style = MaterialTheme.typography.labelSmall.copy(color = MaterialTheme.colorScheme.onSurface, textAlign = TextAlign.Center),
                                autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(minFontSize = 7.sp, maxFontSize = 11.sp),
                            )
                        }
                    }
                }
                rating?.let { Text(it.description, style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp)) }
            }

            OutlinedTextField(
                value = note, onValueChange = { note = it.take(140) },
                label = { Text("Note (optional)") }, modifier = Modifier.fillMaxWidth(), maxLines = 3,
            )

            // Time + photo
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                OptionButton(
                    icon = { Icon(Icons.Filled.Schedule, null) },
                    text = time?.let { DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(it) } ?: "Now",
                    modifier = Modifier.weight(1f),
                ) { showTimePicker = true }
                OptionButton(
                    icon = { Icon(if (photo != null) Icons.Filled.CheckCircle else Icons.Filled.AddAPhoto, null) },
                    text = if (photo != null) "Photo added" else "Add photo",
                    modifier = Modifier.weight(1f),
                ) { pickPhoto.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
            }

            if (canConfess) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).padding(end = 12.dp)) {
                        Text(RegularCokeShame.CONFESS_TOGGLE, fontWeight = FontWeight.SemiBold)
                        Text(if (confess) RegularCokeShame.CONFESS_CAPTION else RegularCokeShame.PRIVATE_CAPTION,
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Switch(checked = confess, onCheckedChange = { confess = it })
                }
            }

            Button(
                onClick = {
                    val custom = if (useCustomSize) Volume.ouncesFromInput(customText, state.metric) else null
                    if (useCustomSize && custom == null) {
                        error = EntryValidator.Result.invalid("Enter a size, like ${Volume.inputText(12.0, state.metric)}.")
                        return@Button
                    }
                    saving = true
                    scope.launch {
                        val (result, _) = vm.addDrink(
                            NewDrink(
                                type = type, brand = brand, note = note, specialEdition = edition,
                                customOunces = custom, rating = rating, photo = photo, stateCode = stateCode,
                                timestamp = resolveTime(time),
                                price = co.brevinb.fridgecig.logic.Pricing.parse(priceText),
                                placeName = place?.takeIf { category.isRestaurant }?.name,
                            ),
                            confess = confess && canConfess,
                        )
                        saving = false
                        val verified = place
                        if (result.isValid && verifyPlace && verified != null && brand == BeverageBrand.DIET_COKE && category.isRestaurant) {
                            // Fire and forget: a failed verify shouldn't block the log.
                            co.brevinb.fridgecig.FridgeCigApp.instance.container.scope.launch {
                                runCatching { co.brevinb.fridgecig.FridgeCigApp.instance.container.guide.submitReport(verified, co.brevinb.fridgecig.guide.DietPour.DIET_COKE, source = "addDrink") }
                            }
                        }
                        if (result.isValid) {
                            sheetState.hide()
                            onDismiss()
                        } else error = result
                    }
                },
                enabled = !saving,
                colors = ButtonDefaults.buttonColors(containerColor = brandColor, contentColor = Color.White),
                modifier = Modifier.fillMaxWidth().height(54.dp),
                shape = RoundedCornerShape(16.dp),
            ) { Text("Log ${type.shortName} ${brand.shortName}", fontWeight = FontWeight.Bold) }
            Spacer(Modifier.height(8.dp))
        }
    }

    if (confirmStray) {
        AlertDialog(
            onDismissRequest = { confirmStray = false },
            title = { Text("Regular Coke? Really?") },
            text = { Text("We'll log it, but it won't count toward your streak, stats, badges or the leaderboard.") },
            confirmButton = { TextButton(onClick = { brand = BeverageBrand.REGULAR_COKE; confirmStray = false }) { Text("Yes, I strayed") } },
            dismissButton = { TextButton(onClick = { confirmStray = false }) { Text("Never mind, I'm loyal") } },
        )
    }

    if (showTimePicker) {
        val now = LocalTime.now()
        val picker = rememberTimePickerState(initialHour = (time ?: now).hour, initialMinute = (time ?: now).minute)
        AlertDialog(
            onDismissRequest = { showTimePicker = false },
            title = { Text("When did you have it?") },
            text = { TimePicker(picker) },
            confirmButton = { TextButton(onClick = { time = LocalTime.of(picker.hour, picker.minute); showTimePicker = false }) { Text("Set") } },
            dismissButton = { TextButton(onClick = { time = null; showTimePicker = false }) { Text("Now") } },
        )
    }

    error?.let { e ->
        AlertDialog(
            onDismissRequest = { error = null },
            title = { Text(e.title) },
            text = { Text(e.message.orEmpty()) },
            confirmButton = { TextButton(onClick = { error = null }) { Text("OK") } },
        )
    }
}

/** A picked clock time means today, or yesterday if that time hasn't happened yet. */
private fun resolveTime(time: LocalTime?): java.time.Instant {
    if (time == null) return java.time.Instant.now()
    val now = LocalDateTime.now()
    var dt = LocalDate.now().atTime(time)
    if (dt.isAfter(now.plusMinutes(5))) dt = dt.minusDays(1)
    return dt.atZone(ZoneId.systemDefault()).toInstant()
}

@Composable
private fun TypeTile(type: DrinkType, selected: Boolean, color: Color, metric: Boolean, onClick: () -> Unit) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        color = if (selected) color.copy(alpha = 0.12f) else MaterialTheme.colorScheme.surfaceContainerLow,
        border = if (selected) BorderStroke(2.dp, color) else null,
        modifier = Modifier.width(100.dp),
    ) {
        Column(Modifier.padding(vertical = 12.dp, horizontal = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            FcIconView(type.icon, null, if (selected) color else MaterialTheme.colorScheme.onSurfaceVariant, 32.dp)
            Spacer(Modifier.height(6.dp))
            Text(type.displayName, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center, maxLines = 2,
                fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal)
            Text(Volume.drink(type.ounces, metric), style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun EditionPicker(selected: SpecialEdition?, onSelect: (SpecialEdition?) -> Unit) {
    var group by remember { mutableStateOf(selected?.category ?: SpecialEditionCategory.LIMITED) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SpecialEditionCategory.entries.forEach { c ->
                FilterChip(selected = group == c, onClick = { group = c }, label = { Text(c.raw) })
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterChip(selected = selected == null, onClick = { onSelect(null) }, label = { Text("None") })
            SpecialEdition.editions(group).forEach { e ->
                FilterChip(
                    selected = selected == e,
                    onClick = { onSelect(if (selected == e) null else e) },
                    label = { Text(e.displayName) },
                    leadingIcon = { Icon(symbolIcon(e.icon), null, Modifier.size(16.dp), tint = Color(e.rarity.color)) },
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun StatePicker(selected: String?, collected: Set<String>, onSelect: (String?) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    ExposedDropdownMenuBox(expanded = expanded, onExpandedChange = { expanded = it }) {
        OutlinedTextField(
            value = selected?.let { StateCan.byCode[it]?.name } ?: "Which state's can?",
            onValueChange = {},
            readOnly = true,
            label = { Text("America 250 state") },
            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded) },
            modifier = Modifier.fillMaxWidth().menuAnchor(MenuAnchorType.PrimaryNotEditable),
        )
        ExposedDropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            DropdownMenuItem(text = { Text("Not sure / skip") }, onClick = { onSelect(null); expanded = false })
            StateCan.all.forEach { s ->
                DropdownMenuItem(
                    text = { Text(if (s.code in collected) "${s.name}  ✓" else s.name) },
                    onClick = { onSelect(s.code); expanded = false },
                )
            }
        }
    }
}

@Composable
private fun OptionButton(icon: @Composable () -> Unit, text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Surface(onClick = onClick, shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = modifier) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Box(Modifier.size(22.dp), contentAlignment = Alignment.Center) { icon() }
            Spacer(Modifier.width(8.dp))
            Text(text, fontWeight = FontWeight.Medium)
        }
    }
}

package today.cypherpunk.lievik.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import today.cypherpunk.lievik.R
import today.cypherpunk.lievik.data.api.Event
import today.cypherpunk.lievik.util.Times

/**
 * One other event of a cluster (the same item from another source): where it
 * came from, when, and the start of its text. A tap opens it.
 */
@Composable
fun ClusterMemberRow(
    event: Event,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    primary: Boolean = false,
    actions: (@Composable ColumnScope.() -> Unit)? = null,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Column(Modifier.fillMaxWidth().clickable(onClick = onOpen).heightIn(min = 48.dp).padding(vertical = 6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                val meta = listOfNotNull(
                    sourceLabel(event.sourceName, event.sourceType),
                    eventTypeLabel(event.eventType)?.takeIf { event.eventType != "original" },
                    event.language?.uppercase(),
                    Times.relative(event.publishedAt).takeIf { it.isNotEmpty() },
                ).joinToString(" · ")
                Text(
                    meta, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
                )
                if (primary) Tag(stringResource(R.string.cluster_primary))
            }
            Text(
                (event.title?.takeIf { it.isNotBlank() } ?: event.content).trim().take(240),
                style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
        }
        actions?.invoke(this)
    }
}

/**
 * "+N about the same item" under a curation card: the cluster's other events,
 * folded away until asked for.
 */
@Composable
fun ClusterMembersFold(stateKey: Long, members: List<Event>, onOpen: (Event) -> Unit) {
    if (members.isEmpty()) return
    var open by rememberSaveable(stateKey) { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth()) {
        HorizontalDivider()
        Row(
            Modifier.fillMaxWidth().clickable { open = !open }.heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                pluralStringResource(R.plurals.cluster_more, members.size, members.size),
                style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f),
            )
            Icon(if (open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
        }
        if (open) members.forEach { member -> ClusterMemberRow(member, onOpen = { onOpen(member) }) }
    }
}

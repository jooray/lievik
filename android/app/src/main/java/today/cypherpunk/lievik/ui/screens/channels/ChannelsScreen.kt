package today.cypherpunk.lievik.ui.screens.channels

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import today.cypherpunk.lievik.util.Times
import today.cypherpunk.lievik.ui.theme.Jost
import today.cypherpunk.lievik.ui.theme.LievikColors
import today.cypherpunk.lievik.ui.theme.flatCardColors
import today.cypherpunk.lievik.ui.theme.flatCardBorder
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material3.Badge
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.NavController
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import today.cypherpunk.lievik.AppContainer
import today.cypherpunk.lievik.R
import today.cypherpunk.lievik.data.api.Channel
import today.cypherpunk.lievik.ui.components.EmptyState
import today.cypherpunk.lievik.ui.components.Hint
import today.cypherpunk.lievik.ui.components.LoadingBox
import today.cypherpunk.lievik.ui.components.ScreenScaffold
import today.cypherpunk.lievik.ui.components.Tag
import today.cypherpunk.lievik.ui.components.appViewModel
import today.cypherpunk.lievik.ui.nav.Routes

class ChannelsViewModel(private val container: AppContainer) : ViewModel() {
    val channels = container.dao.channels().map { rows -> rows.map { it.toModel() } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)
    /** channel id → when something was last sent to it, as on the web's channel list */
    val lastSent = container.dao.channelLastSent().map { rows -> rows.associate { it.channelId to it.lastSentAt } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyMap())
    val refreshing = MutableStateFlow(false)

    fun sync() = viewModelScope.launch {
        refreshing.value = true
        container.sync.sync()
        refreshing.value = false
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChannelsScreen(nav: NavController) {
    val vm = appViewModel { ChannelsViewModel(it) }
    val channels by vm.channels.collectAsState()
    val refreshing by vm.refreshing.collectAsState()
    val lastSent by vm.lastSent.collectAsState()
    ScreenScaffold(
        title = stringResource(R.string.channels_title),
        actions = {
            IconButton(onClick = { nav.navigate(Routes.CHANNELS_AI) }) {
                Icon(Icons.Filled.AutoAwesome, contentDescription = stringResource(R.string.channels_create_with_ai))
            }
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(
                onClick = { nav.navigate(Routes.CHANNEL_NEW) },
                icon = { Icon(Icons.Filled.Add, contentDescription = null) },
                text = { Text(stringResource(R.string.channels_create_channel)) },
            )
        },
    ) { modifier ->
        PullToRefreshBox(refreshing, onRefresh = { vm.sync() }, modifier = modifier) {
            val list = channels
            when {
                list == null -> LoadingBox()
                list.isEmpty() -> EmptyState(stringResource(R.string.channels_empty_title), stringResource(R.string.channels_empty_body)) {
                    Button(onClick = { nav.navigate(Routes.CHANNEL_NEW) }) { Text(stringResource(R.string.channels_create_channel)) }
                    OutlinedButton(onClick = { nav.navigate(Routes.CHANNELS_AI) }) { Text(stringResource(R.string.channels_create_with_ai)) }
                }
                else -> LazyColumn(contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    item { Hint(stringResource(R.string.channels_subtitle)) }
                    items(list, key = { it.id }) { channel -> ChannelRow(channel, lastSent[channel.id]) { nav.navigate(Routes.channel(channel.id)) } }
                }
            }
        }
    }
}

/**
 * One audience: what is waiting for it and when it last got something. Same row
 * as the web's channel list (app/views/channels/_audience_list.html.erb).
 */
@Composable
internal fun ChannelRow(channel: Channel, lastSentAt: String?, onOpen: () -> Unit) {
    val status = LievikColors.status
    Card(
        Modifier.fillMaxWidth().clickable(onClick = onOpen),
        colors = flatCardColors(), border = flatCardBorder(),
        elevation = CardDefaults.cardElevation(0.dp),
    ) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(channel.name, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f, fill = false), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    channel.language?.let { Tag(it.uppercase()) }
                }
                val sentText = lastSentAt?.let { stringResource(R.string.channels_last_sent, Times.relative(it)) }
                Text(
                    sentText ?: stringResource(R.string.channels_never_sent),
                    style = MaterialTheme.typography.bodySmall,
                    color = if (sentText != null) status.sent else status.waiting,
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                channel.description?.takeIf { it.isNotBlank() }?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            Spacer(Modifier.width(16.dp))
            Column(horizontalAlignment = Alignment.End) {
                Text(
                    Times.number(channel.pendingCount),
                    fontFamily = Jost, fontWeight = FontWeight.SemiBold, fontSize = 26.sp, lineHeight = 26.sp,
                    color = if (channel.pendingCount > 0) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.outline,
                )
                Text(stringResource(R.string.channels_waiting), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

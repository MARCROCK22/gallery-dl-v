module version

// version is the version of gallery-dl that this port follows.
pub const version = '1.32.23'

// variant is CHANNEL/SYSTEM: which file of a release this program is.
pub const variant = 'stable/' + $if windows { 'windows' } $else $if macos { 'macos' } $else { 'linux' }

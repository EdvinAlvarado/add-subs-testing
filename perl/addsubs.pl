#!/usr/bin/env perl

our $VERSION = '1.0.0';

use Getopt::Long;
Getopt::Long::Configure('bundling');
use File::Path 'make_path';
use Config;
$Config{useithreads} or die "Perl was not built with thread support. Please install a Perl version with thread support to use this script.\n";
use threads;
use warnings;
use strict;
use feature 'signatures';
use builtin qw(true false);

# Constants
my %langs = (
	'jpn' => 'Japanese',
	'eng' => 'English',
	'spa' => 'Spanish',
	'fra' => 'French',
	'deu' => 'German',
	'ita' => 'Italian',
	'rus' => 'Russian',
	'por' => 'Portuguese',
	'chi' => 'Chinese',
	'kor' => 'Korean'
);

# Command line options
my $sync = false;
my $dir = '.';
my $vidformat = 'mkv';
my $subformat = 'srt';
my $lang = 'jpn';
my $help = false;
GetOptions(
	'sync' => \$sync,
	'dir=s' => \$dir,
	'vf|vidformat=s' => \$vidformat,
	'sf|subformat=s' => \$subformat,
	'lang=s' => \$lang,
	'help' => \$help
) or die "Error in command line arguments\n";

if ($help) {
	print "Usage: $0 [options]\n";
	print "Options:\n";
	print "  --sync            : Synchronize subtitles with video (default: off)\n";
	print "  --dir <directory> : Directory containing video and subtitle files (default: current directory)\n";
	print "  --vf <format>     : Video file format (default: mkv)\n";
	print "  --sf <format>     : Subtitle file format (default: srt)\n";
	print "  --lang <language> : Language code for the subtitle track (default: jpn)\n";
	print "  --help            : Show this help message\n";
	exit;
}

# Validate language code
my $language = $langs{$lang} // 'Unknown';
if ($language eq 'Unknown') {
	die "Unsupported language code: $lang\n";
}

# Get video and subtitle files
my @videos = sort glob("$dir/*.$vidformat");
my @subs = sort glob("$dir/*.$subformat");
if ($#videos != $#subs) {
	die "Number of video files and subtitle files do not match in directory: $dir\n";
}

# User confirmation
print "Found $#videos video files and $#subs subtitle files in directory: $dir\n";
for my $i (0 .. $#videos) {
	my $video = $videos[$i];
	my $subtitle = $subs[$i];
	print "Processing video: $video with subtitle: $subtitle\n";
}
print "Are these pairs correct? (y/n): ";
my $answer = <STDIN>;
chomp $answer;
if ($answer ne 'y') {
	die "Aborting due to user input.\n";
}

# Make output directory
my $output = "$dir/output";
mkdir $output unless -d $output;

# Process videos and subtitles in parallel
my @threads;
for my $i (0 .. $#videos) {
	my $video = $videos[$i];
	my $subtitle = $subs[$i];
	my $t = threads->create(\&addsubs, $video, $subtitle);
	push @threads, $t;
}
for my $t (@threads) {
	$t->join();
}
# -----------------------------------------------------------------------------

# Subroutines
sub mkvmerge ($video, $subtitle) {
	my $video_out = make_path($output, $video);
	my $cmd = "mkvmerge -o \"$video_out\" \"$video\" --language 0:$lang --track-name 0:$language \"$subtitle\"";
	print "Executing: $cmd\n";
	system($cmd) == 0 or die "Failed to execute mkvmerge: $!";
}
sub ffs ($video, $sub) {
	my $cmd = "ffs \"$video\" -i \"$sub\" -o \"$sub\"";
	print "Executing: $cmd\n";
	system($cmd) == 0 or die "Failed to execute ffs: $!";
}
sub addsubs ($video, $sub) {
	if ($sync) {
		ffs("$video", "$sub", "$sub");
	}
	mkvmerge($video, $sub);
	print "$video";
}



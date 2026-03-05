#!/bin/bash

#==============================================================================
# FUNCTION DEFINITIONS
#==============================================================================

# Function to get the counting command - wc includes empty lines, grep does not
get_count_command() {
    if [ "$INCLUDE_EMPTY_LINES" = "true" ]; then
        echo "wc -l"
    else
        echo "grep -c ."
    fi
}

# Function to analyze a single file and return stats
analyze_file() {
    local file="$1"
    local total=0
    local doc=0
    local comment=0
    local empty=0

    if [ -f "$file" ]; then
        total=$(wc -l "$file" 2>/dev/null | awk '{print $1}' || echo 0)

        if grep -q "$DOC_PATTERN" "$file" 2>/dev/null; then
            doc=$(grep -c "$DOC_PATTERN" "$file" 2>/dev/null)
        fi

        if grep -q "$COMMENT_PATTERN" "$file" 2>/dev/null; then
            comment=$(grep -c "$COMMENT_PATTERN" "$file" 2>/dev/null)
        fi

        empty=$(grep -c "^[[:space:]]*$" "$file" 2>/dev/null)
    fi

    local code=$((total - doc - comment - empty))
    echo "$total $doc $comment $empty $code"
}

# Function to analyze directory with optional recursion
analyze_directory() {
    local dir="$1"
    local recursive="${2:-true}"  # Default to recursive

    local maxdepth_param=""
    if [ "$recursive" = "false" ]; then
        maxdepth_param="-maxdepth 1"
    fi

    local total=$(find "$dir" $maxdepth_param -name "*.sol" -type f -exec wc -l {} \; 2>/dev/null | awk '{sum += $1} END {print sum+0}')
    local doc=$(find "$dir" $maxdepth_param -name "*.sol" -type f -exec grep -c "$DOC_PATTERN" {} \; 2>/dev/null | awk '{sum += $1} END {print sum+0}')
    local comment=$(find "$dir" $maxdepth_param -name "*.sol" -type f -exec grep -c "$COMMENT_PATTERN" {} \; 2>/dev/null | awk '{sum += $1} END {print sum+0}')
    local empty=$(find "$dir" $maxdepth_param -name "*.sol" -type f -exec grep -c "^[[:space:]]*$" {} \; 2>/dev/null | awk '{sum += $1} END {print sum+0}')
    local code=$((total - doc - comment - empty))
    local count=$(find "$dir" $maxdepth_param -name "*.sol" -type f | wc -l)
    echo "$total $doc $comment $empty $code $count"
}

# Function to calculate percentages
calculate_percentages() {
    local total=$1
    local doc=$2
    local comment=$3
    local empty=$4
    local code=$5

    local total_comments=$((doc + comment))
    local doc_percent=$(awk "BEGIN {printf \"%.1f\", $doc*100/$total}")
    local comment_percent=$(awk "BEGIN {printf \"%.1f\", $comment*100/$total}")
    local total_comment_percent=$(awk "BEGIN {printf \"%.1f\", $total_comments*100/$total}")
    local empty_percent=$(awk "BEGIN {printf \"%.1f\", $empty*100/$total}")
    local code_percent=$(awk "BEGIN {printf \"%.1f\", $code*100/$total}")

    echo "$doc_percent $comment_percent $total_comment_percent $empty_percent $code_percent"
}

display_separator() {
    echo "---------------------------------------------------------------------------------------------------"
}

display_header() {
    echo "Solidity lines counter"
    display_separator
}

display_directory_table_header() {
    printf "%-*s %6s %6s %6s %6s %6s %6s\n" $(( $INITIAL_DIR_WIDTH - 1 )) "Directory" "Files" "Lines" "Code" "Empty" "Docs" "Cmts"
    display_separator
}

display_contracts_table_header() {
    printf "%-*s %6s %6s %6s %6s %6s\n" $(( $INITIAL_FILE_WIDTH + 6)) "Contract Path" "Lines" "Code" "Empty" "Docs" "Cmts"
    display_separator
}

# Function to display statistics in tree format
display_stats() {
    local total=$1
    local doc=$2
    local comment=$3
    local empty=$4
    local code=$5

    local total_comments=$((doc + comment))
    read doc_percent comment_percent total_comment_percent empty_percent code_percent <<< "$(calculate_percentages $total $doc $comment $empty $code)"

    printf "%-18s %6d\n" "Total lines:" $total
    printf "%-26s %6d %5s%%\n" "├─── Code:" $code $code_percent
    printf "%-26s %6d %5s%%\n" "├─── Empty:" $empty $empty_percent
    printf "%-26s %6d %5s%%\n" "└─┬─ Comments:" $total_comments $total_comment_percent
    printf "%-30s %6d   ├─ %4s%%\n" "  ├───── NatSpec:" $doc $doc_percent
    printf "%-30s %6d   └─ %4s%%\n" "  └───── Regular:" $comment $comment_percent
}

# Function to display directory tree recursively
display_directory_tree() {
    local current_dir="$1"
    local prefix="$2"
    local is_last="$3"
    local base_width="${4:-16}"  # Initial width, configurable

    # Get immediate subdirectories that contain .sol files
    local subdirs=$(find "$current_dir" -mindepth 1 -maxdepth 1 -type d | while read -r subdir; do
        if find "$subdir" -name "*.sol" -type f | head -1 >/dev/null 2>&1; then
            echo "$subdir"
        fi
    done | sort)

    # Check for files directly in current directory
    local direct_files=$(find "$current_dir" -maxdepth 1 -name "*.sol" -type f | wc -l)

        if [ -n "$subdirs" ] || [ "$direct_files" -gt 0 ]; then
        # Convert subdirs to array
        declare -a subdir_array
        while IFS= read -r subdir; do
            [ -n "$subdir" ] && subdir_array+=("$subdir")
        done <<< "$subdirs"

        # Add direct files as a special entry if they exist and we have subdirs
        local show_root=false
        if [ "$direct_files" -gt 0 ] && [ "${#subdir_array[@]}" -gt 0 ]; then
            show_root=true
        fi

        local total_items=${#subdir_array[@]}
        if [ "$show_root" = "true" ]; then
            total_items=$((total_items + 1))
        fi
        local current_item=0

        # Show root files first if they exist and we have subdirs
        if [ "$show_root" = "true" ]; then
            current_item=$((current_item + 1))
            read rf_total rf_doc rf_comment rf_empty rf_code rf_count <<< "$(analyze_directory "$current_dir" false)"

            # Use fixed column width - ensure numbers always start at same position
            printf "%s├─── %-*s%6d %6d %6d %6d %6d %6d\n" "$prefix" $((base_width - ${#prefix} - 5)) "(root):" $rf_count $rf_total $rf_code $rf_empty $rf_doc $rf_comment
        fi

        # Display subdirectories
        for i in "${!subdir_array[@]}"; do
            local subdir="${subdir_array[$i]}"
            current_item=$((current_item + 1))
            # Check if this is the last subdirectory (not counting root files)
            local item_is_last=false
            if [ "$i" -eq "$((${#subdir_array[@]} - 1))" ]; then
                item_is_last=true
            fi

            # Calculate stats for this subdirectory (including all nested files)
            read sub_total sub_doc sub_comment sub_empty sub_code sub_count <<< "$(analyze_directory "$subdir" true)"

            local dir_name=$(basename "$subdir")

            # Check if this directory has subdirectories with .sol files
            local has_subdirs=$(find "$subdir" -mindepth 1 -maxdepth 1 -type d | while read -r nested; do
                find "$nested" -name "*.sol" -type f | head -1 >/dev/null 2>&1 && echo "yes" && break
            done)

            local tree_symbol="├─"
            if [ "$item_is_last" = "true" ]; then
                tree_symbol="└─"
            fi

            # Use fixed width for entire directory column instead of calculating variable widths
            if [ -n "$has_subdirs" ]; then
                printf "%s%s┬─ %-*s%6d %6d %6d %6d %6d %6d\n" "$prefix" "$tree_symbol" $((base_width - ${#prefix} - 5 )) "$dir_name/:" $sub_count $sub_total $sub_code $sub_empty $sub_doc $sub_comment

                # Recursively display subdirectories
                local new_prefix="$prefix"
                if [ "$item_is_last" = "true" ]; then
                    new_prefix="${prefix}  "
                else
                    new_prefix="${prefix}│ "
                fi
                display_directory_tree "$subdir" "$new_prefix" "$item_is_last" $base_width
            else
                printf "%s%s── %-*s%6d %6d %6d %6d %6d %6d\n" "$prefix" "$tree_symbol" $((base_width - ${#prefix} - 5)) "$dir_name/:" $sub_count $sub_total $sub_code $sub_empty $sub_doc $sub_comment
            fi
        done
    fi
}

#==============================================================================
# CONFIGURATION AND SETUP
#==============================================================================

# Regex patterns for different comment types
DOC_PATTERN="^[[:space:]]*///"
COMMENT_PATTERN="^[[:space:]]*//[^/]"

# Default: exclude empty lines
INCLUDE_EMPTY_LINES=false

# Directory name column width (gets reduced by 2 for each recursion level)
INITIAL_DIR_WIDTH=57
INITIAL_FILE_WIDTH=57

#==============================================================================
# COMMAND LINE ARGUMENT PARSING
#==============================================================================

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            echo "Usage: $0 <path>"
            echo "Options:"
            echo "  -h, --help             Show this help message"
            echo ""
            echo "Examples:"
            echo "  $0 src                         # Analyze entire src directory"
            echo "  $0 src/contracts               # Analyze contracts directory"
            echo "  $0 src/contracts/Factory.sol   # Analyze single file"
            exit 0
            ;;
        -*)
            echo "Unknown option $1"
            echo "Use -h or --help for usage information"
            exit 1
            ;;
        *)
            INPUT_PATH="$1"
            shift
            ;;
    esac
done

# Check if path parameter is provided
if [ -z "$INPUT_PATH" ]; then
    echo "Usage: $0 <path>"
    echo "Use -h or --help for more information"
    exit 1
fi

#==============================================================================
# MAIN EXECUTION
#==============================================================================

# Handle different input types
if [ -f "$INPUT_PATH" ]; then
    # If it's a file, check if it's a .sol file
    if [[ "$INPUT_PATH" == *.sol ]]; then
        # Analyze single file
        display_header
        read file_total file_doc file_comment file_empty file_code <<< "$(analyze_file "$INPUT_PATH")"

        echo ""
        printf "%-18s %6s\n" "File:" "$(basename "$INPUT_PATH")"
        display_stats $file_total $file_doc $file_comment $file_empty $file_code

        exit 0
    else
        echo "Error: '$INPUT_PATH' is not a .sol file."
        echo "This script only analyzes Solidity (.sol) files and directories containing them."
        exit 1
    fi
elif [ -d "$INPUT_PATH" ]; then
    # If it's a directory, set the base path
    BASE_PATH="$INPUT_PATH"
else
    # If it's not a file or directory, exit with an error
    echo "Error: '$INPUT_PATH' does not exist."
    echo "Please provide:"
    echo "  - A directory containing .sol files"
    echo "  - A single .sol file to analyze"
    exit 1
fi

# Count total lines in all Solidity files recursively
read total_lines doc_lines comment_lines empty_lines code_lines file_count <<< "$(analyze_directory "$BASE_PATH" true)"

if [ "$file_count" -eq 0 ]; then
    echo "No .sol files found in '$BASE_PATH'"
    exit 0
fi

display_header
printf "%-18s %6d\n" "Total files:" $file_count
echo ""
display_stats $total_lines $doc_lines $comment_lines $empty_lines $code_lines

echo ""
display_directory_table_header

printf "%-*s%6d %6d %6d %6d %6d %6d\n" $INITIAL_DIR_WIDTH "$(basename "$BASE_PATH")/:" $file_count $total_lines $code_lines $empty_lines $doc_lines $comment_lines

# Display the directory tree starting from BASE_PATH
display_directory_tree "$BASE_PATH" "" false $INITIAL_DIR_WIDTH

# List all contracts with their line counts
echo ""
display_contracts_table_header
for file in $(find "$BASE_PATH" -name "*.sol" -type f | sort); do
  if [ -f "$file" ]; then
    read file_total file_doc file_comment file_empty file_code <<< "$(analyze_file "$file")"
    printf "%-*s %6d %6d %6d %6d %6d\n" $(( $INITIAL_FILE_WIDTH + 6 )) "$file" $file_total $file_code $file_empty $file_doc $file_comment
  fi
done

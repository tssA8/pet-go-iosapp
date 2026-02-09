//
//  DatePickerStripView.swift
//  snowballv2
//
//  HomeKit 風格週曆選擇器
//

import SwiftUI

// HomeKit-style horizontal date picker showing a week
struct DatePickerStripView: View {
    @Binding var selectedDate: Date
    var onDateSelected: ((Date) -> Void)?
    
    @State private var currentWeekStart: Date = Date()
    
    private let calendar = Calendar.current
    private let weekdaySymbols = ["一", "二", "三", "四", "五", "六", "日"]
    
    // 顯示當週的日期
    private var weekDates: [Date] {
        // 從 currentWeekStart 所在的週一開始
        let weekday = calendar.component(.weekday, from: currentWeekStart)
        // 1=Sun, 2=Mon, ... 7=Sat. Adjust to make Mon=0
        let daysFromMonday = (weekday == 1) ? 6 : (weekday - 2)
        
        guard let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: currentWeekStart) else {
            return []
        }
        
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: monday)
        }
    }
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                // Previous Week
                Button(action: previousWeek) {
                    Image(systemName: "chevron.left")
                        .font(.body)
                        .foregroundColor(.gray)
                        .padding(8)
                }
                
                Spacer()
                
                // Date Cells
                HStack(spacing: 8) {
                    ForEach(Array(weekDates.enumerated()), id: \.offset) { index, date in
                        dateCell(date: date, weekdayIndex: index)
                    }
                }
                
                Spacer()
                
                // Next Week
                Button(action: nextWeek) {
                    Image(systemName: "chevron.right")
                        .font(.body)
                        .foregroundColor(.gray)
                        .padding(8)
                }
                // Don't allow going into future weeks if we want strict control, but "checking next week's Monday" is complex.
                // For now, let user scroll. Or disable if next week start > today.
                .disabled(isNextWeekFuture)
            }
            .padding(.horizontal, 4)
        }
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.8)) // Dark background for strip
        .onAppear {
            currentWeekStart = selectedDate
        }
        .onChange(of: selectedDate) { newDate in
            // If selected date jumps out of view, update view
            if !isDateInCurrentView(newDate) {
                currentWeekStart = newDate
            }
        }
    }
    
    private var isNextWeekFuture: Bool {
        guard let nextWeek = calendar.date(byAdding: .day, value: 7, to: currentWeekStart) else { return false }
        let weekday = calendar.component(.weekday, from: nextWeek)
        let daysFromMonday = (weekday == 1) ? 6 : (weekday - 2)
        guard let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: nextWeek) else { return false }
        
        return monday > Date()
    }
    
    private func isDateInCurrentView(_ date: Date) -> Bool {
        weekDates.contains { calendar.isDate($0, inSameDayAs: date) }
    }
    
    @ViewBuilder
    private func dateCell(date: Date, weekdayIndex: Int) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let day = calendar.component(.day, from: date)
        
        Button {
            selectedDate = date
            onDateSelected?(date)
        } label: {
            VStack(spacing: 6) {
                // Weekday (Mon, Tue...)
                Text(weekdaySymbols[weekdayIndex])
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundColor(.gray)
                
                // Day Number (Container)
                ZStack {
                    if isSelected {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 30, height: 30)
                    } else if isToday {
                         // Optional: Mark today subtly if not selected
                         Circle()
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 30, height: 30)
                    }
                    
                    Text("\(day)")
                        .font(.system(.subheadline, design: .rounded))
                        .fontWeight(isSelected ? .bold : .regular)
                        .foregroundColor(isSelected ? .white : (isToday ? .orange : .white))
                }
            }
            .frame(width: 36)
        }
        // Disable future days
        .disabled(date > Date())
        .opacity(date > Date() ? 0.3 : 1.0)
    }
    
    private func previousWeek() {
        if let newDate = calendar.date(byAdding: .day, value: -7, to: currentWeekStart) {
            currentWeekStart = newDate
        }
    }
    
    private func nextWeek() {
        if let newDate = calendar.date(byAdding: .day, value: 7, to: currentWeekStart) {
             currentWeekStart = newDate
        }
    }
}

// MARK: - Preview

#if DEBUG
struct DatePickerStripView_Previews: PreviewProvider {
    static var previews: some View {
        DatePickerStripView(selectedDate: .constant(Date()))
            .background(Color.black)
            .preferredColorScheme(.dark)
    }
}
#endif

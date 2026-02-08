//
//  DatePickerStripView.swift
//  snowballv2
//
//  HomeKit 風格週曆選擇器
//

import SwiftUI

/// HomeKit-style horizontal date picker showing a week
struct DatePickerStripView: View {
    @Binding var selectedDate: Date
    var onDateSelected: ((Date) -> Void)?
    
    private let calendar = Calendar.current
    
    // 顯示當週的日期
    private var weekDates: [Date] {
        let today = Date()
        let weekday = calendar.component(.weekday, from: today)
        // 從週一開始 (weekday: 1=Sun, 2=Mon, ... 7=Sat)
        let daysFromMonday = (weekday == 1) ? 6 : (weekday - 2)
        guard let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: today) else {
            return []
        }
        
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: monday)
        }
    }
    
    // 週幾的縮寫
    private let weekdaySymbols = ["一", "二", "三", "四", "五", "六", "日"]
    
    var body: some View {
        VStack(spacing: 8) {
            // 月份標題 + 箭頭
            HStack {
                Button(action: previousWeek) {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                // 日期列表
                HStack(spacing: 0) {
                    ForEach(Array(weekDates.enumerated()), id: \.offset) { index, date in
                        dateCell(date: date, weekdayIndex: index)
                    }
                }
                
                Spacer()
                
                Button(action: nextWeek) {
                    Image(systemName: "chevron.right")
                        .font(.title3)
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .background(Color(.systemGray6).opacity(0.3))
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
            VStack(spacing: 4) {
                // 週幾
                Text(weekdaySymbols[weekdayIndex])
                    .font(.caption2)
                    .foregroundColor(.gray)
                
                // 日期數字
                ZStack {
                    if isSelected {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 32, height: 32)
                    }
                    
                    Text("\(day)")
                        .font(.system(.body, design: .rounded))
                        .fontWeight(isToday ? .bold : .medium)
                        .foregroundColor(isSelected ? .white : (isToday ? .orange : .white))
                }
            }
            .frame(width: 40, height: 50)
        }
    }
    
    private func previousWeek() {
        if let newDate = calendar.date(byAdding: .day, value: -7, to: selectedDate) {
            selectedDate = newDate
            onDateSelected?(newDate)
        }
    }
    
    private func nextWeek() {
        if let newDate = calendar.date(byAdding: .day, value: 7, to: selectedDate) {
            // 不能超過今天
            if newDate <= Date() {
                selectedDate = newDate
                onDateSelected?(newDate)
            }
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
